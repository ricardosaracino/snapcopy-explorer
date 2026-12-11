#include <windows.h>
#include <appmodel.h>
#include <shobjidl.h>
#include <shlwapi.h>
#include <strsafe.h>
#include <wrl.h>
#include <wrl/module.h>
#include "PackageIdentity.h"

using namespace Microsoft::WRL;

static HMODULE moduleHandle;

class __declspec(uuid("f671511c-2c34-4ef6-bafe-de89cff5cb09")) ShareCommand final
    : public RuntimeClass<RuntimeClassFlags<ClassicCom>, IExplorerCommand, IObjectWithSite>
{
    ComPtr<IUnknown> site;

public:
    IFACEMETHODIMP GetTitle(IShellItemArray*, PWSTR* title) override
    {
        if (!title) return E_POINTER;
        return SHStrDupW(L"Share with Snap Copy", title);
    }

    IFACEMETHODIMP GetIcon(IShellItemArray*, PWSTR* icon) override
    {
        if (!icon) return E_POINTER;
        *icon = nullptr;
        WCHAR path[MAX_PATH];
        DWORD length = GetModuleFileNameW(moduleHandle, path, ARRAYSIZE(path));
        if (!length || length >= ARRAYSIZE(path)) return E_FAIL;
        WCHAR location[MAX_PATH + 16];
        HRESULT result = StringCchPrintfW(location, ARRAYSIZE(location), L"%s,-101", path);
        return FAILED(result) ? result : SHStrDupW(location, icon);
    }

    IFACEMETHODIMP GetToolTip(IShellItemArray*, PWSTR* tooltip) override
    {
        if (!tooltip) return E_POINTER;
        return SHStrDupW(L"Upload the selected files and get a QR code and download link.", tooltip);
    }

    IFACEMETHODIMP GetCanonicalName(GUID* name) override
    {
        if (!name) return E_POINTER;
        *name = __uuidof(ShareCommand);
        return S_OK;
    }

    IFACEMETHODIMP GetState(IShellItemArray* items, BOOL, EXPCMDSTATE* state) override
    {
        if (!state) return E_POINTER;
        *state = ECS_HIDDEN;
        if (!items) return S_OK;
        DWORD count = 0;
        HRESULT result = items->GetCount(&count);
        if (FAILED(result)) return result;
        if (!count) return S_OK;

        // Only inspect shell attributes here; menu construction must not open files or use the network.
        SFGAOF folders = 0;
        result = items->GetAttributes(SIATTRIBFLAGS_OR, SFGAO_FOLDER, &folders);
        if (FAILED(result)) return result;
        if (folders & SFGAO_FOLDER) return S_OK;
        SFGAOF attributes = 0;
        result = items->GetAttributes(SIATTRIBFLAGS_AND, SFGAO_FILESYSTEM, &attributes);
        if (FAILED(result)) return result;
        if (attributes & SFGAO_FILESYSTEM) *state = ECS_ENABLED;
        return S_OK;
    }

    IFACEMETHODIMP Invoke(IShellItemArray* items, IBindCtx*) override
    {
        EXPCMDSTATE state;
        HRESULT result = GetState(items, TRUE, &state);
        if (FAILED(result)) return result;
        if (state != ECS_ENABLED) return E_INVALIDARG;

        PACKAGE_ID identity = {};
        identity.name = const_cast<PWSTR>(SNAPCOPY_PACKAGE_NAME);
        identity.publisher = const_cast<PWSTR>(SNAPCOPY_PACKAGE_PUBLISHER);
        WCHAR family[PACKAGE_FAMILY_NAME_MAX_LENGTH + 1];
        UINT32 length = ARRAYSIZE(family);
        LONG error = PackageFamilyNameFromId(&identity, &length, family);
        if (error != ERROR_SUCCESS) return HRESULT_FROM_WIN32(error);
        WCHAR appId[APPLICATION_USER_MODEL_ID_MAX_LENGTH + 1];
        result = StringCchPrintfW(appId, ARRAYSIZE(appId), L"%s!%s", family, SNAPCOPY_APPLICATION_ID);
        if (FAILED(result)) return result;

        ComPtr<IApplicationActivationManager> activation;
        result = CoCreateInstance(CLSID_ApplicationActivationManager, nullptr, CLSCTX_LOCAL_SERVER,
            IID_PPV_ARGS(&activation));
        if (SUCCEEDED(result))
        {
            CoAllowSetForegroundWindow(activation.Get(), nullptr);
            DWORD processId;
            // Windows brokers the selected StorageFiles to the UWP app, preserving file access.
            result = activation->ActivateForFile(appId, items, L"SnapCopyShare", &processId);
        }
        if (FAILED(result))
        {
            HWND owner = nullptr;
            if (site) IUnknown_GetWindow(site.Get(), &owner);
            WCHAR message[256];
            StringCchPrintfW(message, ARRAYSIZE(message),
                L"Couldn’t open Snap Copy (0x%08X). Try Share > Snap Copy, or redeploy the app.",
                static_cast<unsigned int>(result));
            MessageBoxW(owner, message, L"Snap Copy", MB_OK | MB_ICONERROR);
        }
        return result;
    }

    IFACEMETHODIMP GetFlags(EXPCMDFLAGS* flags) override
    {
        if (!flags) return E_POINTER;
        *flags = ECF_DEFAULT;
        return S_OK;
    }

    IFACEMETHODIMP EnumSubCommands(IEnumExplorerCommand** commands) override
    {
        if (!commands) return E_POINTER;
        *commands = nullptr;
        return E_NOTIMPL;
    }

    IFACEMETHODIMP SetSite(IUnknown* siteObject) override { site = siteObject; return S_OK; }
    IFACEMETHODIMP GetSite(REFIID iid, void** object) override
    {
        if (!object) return E_POINTER;
        *object = nullptr;
        return site ? site->QueryInterface(iid, object) : E_FAIL;
    }
};

CoCreatableClass(ShareCommand);

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID)
{
    if (reason == DLL_PROCESS_ATTACH) moduleHandle = instance;
    return TRUE;
}

STDAPI DllGetClassObject(REFCLSID clsid, REFIID iid, void** result)
{
    return Module<InProc>::GetModule().GetClassObject(clsid, iid, result);
}

STDAPI DllCanUnloadNow()
{
    return Module<InProc>::GetModule().GetObjectCount() == 0 ? S_OK : S_FALSE;
}
