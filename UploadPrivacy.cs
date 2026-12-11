using System;
using System.Threading.Tasks;
using Windows.Data.Json;
using Windows.Storage;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;

namespace SnapCopy
{
    internal static class UploadPrivacy
    {
        // Increase this when the upload disclosure or data use materially changes.
        private const int ConsentVersion = 1;
        private const string ConsentSetting = "UploadConsentVersion";
        private const string Disclosure =
            "Snap Copy sends the selected files and their filenames to snapcopy.cc over HTTPS. " +
            "Anyone with the download link or QR code can access those files. " +
            "This is an online transfer, not a direct connection to your phone. " +
            "The service advertises availability for up to one hour; it is not a backup. " +
            "Closing this window does not delete files already uploaded.";

        internal static async Task<bool> EnsureConsentAsync()
        {
            var settings = ApplicationData.Current.LocalSettings.Values;
            if (settings.TryGetValue(ConsentSetting, out var version) && version is int accepted && accepted == ConsentVersion)
                return true;

            var dialog = new ContentDialog
            {
                Title = "Upload files to Snap Copy?",
                Content = await CreateContentAsync(),
                PrimaryButtonText = "Upload files",
                CloseButtonText = "Cancel",
                DefaultButton = ContentDialogButton.Close
            };
            if (await dialog.ShowAsync() != ContentDialogResult.Primary) return false;
            settings[ConsentSetting] = ConsentVersion;
            return true;
        }

        internal static async Task ShowSettingsAsync()
        {
            var dialog = new ContentDialog
            {
                Title = "Privacy & sharing",
                Content = await CreateContentAsync(),
                PrimaryButtonText = "Ask before uploading again",
                CloseButtonText = "Close",
                DefaultButton = ContentDialogButton.Close
            };
            if (await dialog.ShowAsync() == ContentDialogResult.Primary)
                ApplicationData.Current.LocalSettings.Values.Remove(ConsentSetting);
        }

        private static async Task<StackPanel> CreateContentAsync()
        {
            var panel = new StackPanel { Spacing = 12 };
            panel.Children.Add(new TextBlock { Text = Disclosure, TextWrapping = TextWrapping.Wrap });
            panel.Children.Add(new TextBlock
            {
                Text = "Your upload choice is remembered on this device. You can reset it here at any time. " +
                       "Resetting it affects future transfers; it does not cancel a transfer or delete existing uploads.",
                TextWrapping = TextWrapping.Wrap
            });
            var file = await StorageFile.GetFileFromApplicationUriAsync(new Uri("ms-appx:///AppSettings.json"));
            var settings = JsonObject.Parse(await FileIO.ReadTextAsync(file));
            var policyUrl = settings.GetNamedString("privacyPolicyUrl", "");
            if (string.IsNullOrWhiteSpace(policyUrl)) return panel;
            if (!Uri.TryCreate(policyUrl, UriKind.Absolute, out var policy) || policy.Scheme != Uri.UriSchemeHttps)
                throw new InvalidOperationException("The privacy policy address must use HTTPS.");
            if (policy.Host.Equals("snapcopy.cc", StringComparison.OrdinalIgnoreCase) && policy.AbsolutePath == "/")
                panel.Children.Add(new TextBlock
                {
                    Text = "On the website, choose Privacy Statement from the menu.",
                    TextWrapping = TextWrapping.Wrap
                });
            panel.Children.Add(new HyperlinkButton { Content = "Read the privacy policy", NavigateUri = policy });
            return panel;
        }
    }
}
