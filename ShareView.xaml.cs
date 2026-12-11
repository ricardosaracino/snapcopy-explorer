using System;
using Windows.UI.Xaml;

namespace SnapCopy
{
    public sealed partial class ShareView
    {
        public ShareView()
        {
            InitializeComponent();
        }

        private async void OnPrivacyClicked(object sender, RoutedEventArgs args)
        {
            try
            {
                await UploadPrivacy.ShowSettingsAsync();
            }
            catch (Exception error)
            {
                ActivationError.Report(error, null, message =>
                {
                    Status.Text = message;
                    StatusRow.Visibility = Visibility.Visible;
                });
            }
        }
    }
}
