using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Threading.Tasks;
using QRCoder;
using Windows.ApplicationModel.Activation;
using Windows.ApplicationModel.DataTransfer.ShareTarget;
using Windows.Storage;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;
using Windows.UI.Xaml.Media.Imaging;
using Windows.Web.Http;

namespace SnapCopy
{
    sealed partial class App : Application
    {
        public App() { InitializeComponent(); }

        protected override void OnLaunched(LaunchActivatedEventArgs args)
        {
            Window.Current.Content = new TextBlock
            {
                Margin = new Thickness(24),
                TextWrapping = TextWrapping.Wrap,
                Text = "Select files in File Explorer, right-click, then choose Share with → Snap Copy."
            };
            Window.Current.Activate();
        }

        protected override async void OnShareTargetActivated(ShareTargetActivatedEventArgs args)
        {
            var transfer = new Transfer(args.ShareOperation);
            Window.Current.Content = new ScrollViewer { Content = transfer.Panel };
            Window.Current.Activate();
            await transfer.StartAsync();
        }
    }

    sealed class Transfer
    {
        private static readonly HttpClient Client = new HttpClient();
        private readonly ShareOperation operation;
        private readonly Guid group = Guid.NewGuid();
        private readonly TextBlock status = new TextBlock { TextWrapping = TextWrapping.Wrap };
        private readonly ProgressBar progress = new ProgressBar { IsIndeterminate = true };
        private readonly TextBlock percentage = new TextBlock();
        private readonly List<ulong> sizes = new List<ulong>();
        private double totalBytes;
        private double confirmedBytes;
        private IReadOnlyList<StorageFile> files;
        private int uploaded;

        internal StackPanel Panel { get; } = new StackPanel { Margin = new Thickness(24), Spacing = 12 };

        internal Transfer(ShareOperation operation)
        {
            this.operation = operation;
            Panel.Children.Add(status);
            Panel.Children.Add(progress);
            Panel.Children.Add(percentage);
        }

        internal async Task StartAsync()
        {
            try
            {
                status.Text = "Reading selected files…";
                operation.ReportStarted();
                var items = await operation.Data.GetStorageItemsAsync();
                files = items.OfType<StorageFile>().ToList();
                if (files.Count == 0 || files.Count != items.Count)
                    throw new InvalidOperationException("Select individual files in File Explorer.");
                if (files.Select(f => f.Name).Distinct(StringComparer.OrdinalIgnoreCase).Count() != files.Count)
                    throw new InvalidOperationException("Two selected files have the same name. Rename one before sharing them together.");
                operation.ReportDataRetrieved();
                foreach (var file in files)
                {
                    var properties = await file.GetBasicPropertiesAsync();
                    sizes.Add(properties.Size);
                    totalBytes += properties.Size;
                }
                progress.IsIndeterminate = false;
                ShowProgress(0);
            }
            catch (Exception ex)
            {
                operation.ReportError(ex.Message);
                return;
            }
            await UploadAsync();
        }

        private async Task UploadAsync()
        {
            try
            {
                while (uploaded < files.Count)
                {
                    var file = files[uploaded];
                    status.Text = $"Uploading {uploaded + 1} of {files.Count} · {file.Name}";
                    using (var stream = await file.OpenReadAsync())
                    using (var form = new HttpMultipartFormDataContent())
                    {
                        form.Add(new HttpStreamContent(stream), "file", file.Name);
                        bool active = true;
                        var updates = new Progress<HttpProgress>(p =>
                        {
                            if (!active) return;
                            double fraction = p.TotalBytesToSend.GetValueOrDefault() > 0
                                ? Math.Min(1, (double)p.BytesSent / p.TotalBytesToSend.Value)
                                : Math.Min(1, p.BytesSent / Math.Max(1d, sizes[uploaded]));
                            ShowProgress(sizes[uploaded] * fraction);
                        });
                        try
                        {
                            using (var response = await Client.PostAsync(new Uri($"https://snapcopy.cc/api/upload/{group:D}"), form).AsTask(updates))
                            {
                                response.EnsureSuccessStatusCode();
                                var receipt = Windows.Data.Json.JsonObject.Parse(await response.Content.ReadAsStringAsync());
                                if (string.IsNullOrEmpty(receipt.GetNamedString("encFilename")))
                                    throw new InvalidOperationException("Snap Copy returned an incomplete upload receipt.");
                            }
                        }
                        finally { active = false; }
                    }
                    confirmedBytes += sizes[uploaded];
                    uploaded++;
                    ShowProgress(0);
                }

                var link = $"https://snapcopy.cc/download/{group:D}";
                var image = CreateQr(link);
                status.Text = $"Uploaded {uploaded} of {files.Count}. Scan to open on your phone.";
                Panel.Children.Add(image);
                Panel.Children.Add(new TextBlock { Text = link, IsTextSelectionEnabled = true, TextWrapping = TextWrapping.Wrap });
                var done = new Button { Content = "Done" };
                done.Click += (s, e) => operation.ReportCompleted();
                Panel.Children.Add(done);
            }
            catch (Exception ex)
            {
                ShowProgress(0);
                status.Text = uploaded < files.Count
                    ? $"Uploaded {uploaded} of {files.Count}. Couldn’t upload {files[uploaded].Name}. {ex.Message}"
                    : $"Files uploaded. Couldn’t display the QR code. {ex.Message}";
                var retry = new Button { Content = "Retry" };
                Panel.Children.Add(retry);
                retry.Click += async (s, e) =>
                {
                    retry.IsEnabled = false;
                    Panel.Children.Remove(retry);
                    await UploadAsync();
                };
            }
        }

        private void ShowProgress(double currentBytes)
        {
            double fraction = totalBytes > 0
                ? (confirmedBytes + currentBytes) / totalBytes
                : (double)uploaded / files.Count;
            int value = uploaded == files.Count ? 100 : Math.Min(99, (int)(fraction * 100));
            progress.Value = value;
            percentage.Text = $"{value}%";
        }

        private static Image CreateQr(string link)
        {
            using (var generator = new QRCodeGenerator())
            using (var data = generator.CreateQrCode(link, QRCodeGenerator.ECCLevel.M))
            {
                const int scale = 6;
                var modules = data.ModuleMatrix;
                int size = modules.Count * scale;
                var pixels = new byte[size * size * 4];
                for (int y = 0; y < size; y++)
                {
                    for (int x = 0; x < size; x++)
                    {
                        byte shade = modules[y / scale][x / scale] ? (byte)0 : (byte)255;
                        int offset = (y * size + x) * 4;
                        pixels[offset] = pixels[offset + 1] = pixels[offset + 2] = shade;
                        pixels[offset + 3] = 255;
                    }
                }
                var bitmap = new WriteableBitmap(size, size);
                using (var output = bitmap.PixelBuffer.AsStream())
                    output.Write(pixels, 0, pixels.Length);
                bitmap.Invalidate();
                return new Image { Source = bitmap, Width = size, Height = size, HorizontalAlignment = HorizontalAlignment.Left };
            }
        }
    }
}
