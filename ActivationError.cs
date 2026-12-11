using System;

namespace SnapCopy
{
    internal static class ActivationError
    {
        // Activation callbacks must return void. Error reporting must not throw back into them.
        internal static void Report(Exception error, Action<string> reportToShareHost, Action<string> showInWindow)
        {
            if (reportToShareHost != null)
            {
                try
                {
                    reportToShareHost(error.Message);
                    return;
                }
                catch (Exception)
                {
                    // Windows may have already closed the share operation; try the app window.
                }
            }

            try
            {
                showInWindow(error.Message);
            }
            catch (Exception)
            {
                // The window can also close while awaiting an upload. No UI remains to report to.
            }
        }
    }
}
