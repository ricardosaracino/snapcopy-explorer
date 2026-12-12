using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Threading;
using System.Threading.Tasks;
using QRCoder;
using Windows.ApplicationModel.Activation;
using Windows.ApplicationModel.DataTransfer;
using Windows.ApplicationModel.DataTransfer.ShareTarget;
using Windows.Foundation;
using Windows.Storage;
using Windows.UI;
using Windows.UI.Popups;
using Windows.UI.ViewManagement;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;
using Windows.UI.Xaml.Media;
using Windows.UI.Xaml.Media.Imaging;
using Windows.Web.Http;

namespace SnapCopy
{
    sealed partial class App
    {
        private bool _showingTransferNotice;

        public App()
        {
            InitializeComponent();
        }

        protected override void OnLaunched(LaunchActivatedEventArgs args)
        {
            if (Window.Current.Content != null)
            {
                Window.Current.Activate();
                return;
            }
            SetWindowColors();
            var content = CreateMessageView(
                "Select files in File Explorer, right-click, then choose Share with Snap Copy. You can also choose Share → Snap Copy.");
            Window.Current.Content = content;
            Window.Current.Activate();
            FitWindowToContent(content);
        }

        private static HyperlinkButton CreatePrivacyButton()
        {
            var button = new HyperlinkButton
            {
                Content = "Privacy & sharing",
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Top,
                Foreground = new SolidColorBrush(Color.FromArgb(255, 161, 161, 170)),
                FontSize = 12,
                Padding = new Thickness(0),
                MinHeight = 20
            };
            button.Click += OnPrivacyClicked;
            return button;
        }

        private static async void OnPrivacyClicked(object sender, RoutedEventArgs args)
        {
            try
            {
                await UploadPrivacy.ShowSettingsAsync();
            }
            catch (Exception error)
            {
                ActivationError.Report(error, null, ShowActivationError);
            }
        }

        protected override async void OnShareTargetActivated(ShareTargetActivatedEventArgs args)
        {
            try
            {
                SetWindowColors();
                var transfer = new Transfer(args.ShareOperation);
                Window.Current.Content = new ScrollViewer
                {
                    Background = new SolidColorBrush(Colors.Black),
                    HorizontalContentAlignment = HorizontalAlignment.Stretch,
                    HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
                    Content = transfer.Panel
                };
                Window.Current.Activate();
                await transfer.StartAsync();
            }
            catch (Exception error)
            {
                ActivationError.Report(error, message => args.ShareOperation.ReportError(message), ShowActivationError);
            }
        }

        protected override async void OnFileActivated(FileActivatedEventArgs args)
        {
            try
            {
                // Preserve the active upload and its download link on another Explorer activation.
                if (Window.Current.Content is ScrollViewer)
                {
                    Window.Current.Activate();
                    if (_showingTransferNotice) return;
                    _showingTransferNotice = true;
                    try
                    {
                        await new MessageDialog(
                            "Finish the current transfer and close its window before sharing more files.",
                            "Snap Copy is already sharing").ShowAsync();
                    }
                    finally
                    {
                        _showingTransferNotice = false;
                    }
                    return;
                }
                SetWindowColors();
                var transfer = new Transfer(null, args.Files);
                Window.Current.Content = new ScrollViewer
                {
                    Background = new SolidColorBrush(Colors.Black),
                    HorizontalContentAlignment = HorizontalAlignment.Stretch,
                    HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
                    Content = transfer.Panel
                };
                Window.Current.Activate();
                await transfer.StartAsync();
            }
            catch (Exception error)
            {
                ActivationError.Report(error, null, ShowActivationError);
            }
        }

        private static void ShowActivationError(string message)
        {
            var content = CreateMessageView(
                $"Unable to share.\n\n{message}\n\nClose this window and try sharing the files again.");
            Window.Current.Content = content;
            Window.Current.Activate();
            FitWindowToContent(content);
        }

        private static Border CreateMessageView(string message)
        {
            return new Border
            {
                Background = new SolidColorBrush(Colors.Black),
                Padding = new Thickness(24),
                Child = new Grid
                {
                    Children =
                    {
                        new TextBlock
                        {
                            Foreground = new SolidColorBrush(Colors.White),
                            TextWrapping = TextWrapping.Wrap,
                            Margin = new Thickness(0, 40, 0, 0),
                            Text = message
                        },
                        CreatePrivacyButton()
                    }
                }
            };
        }

        internal static void FitWindowToContent(FrameworkElement content)
        {
            // Measure in effective pixels so each screen fits its text and controls.
            // Transfers remain scrollable if Windows constrains or declines the resize.
            const double width = 550;
            content.Measure(new Size(width, double.PositiveInfinity));
            var view = ApplicationView.GetForCurrentView();
            view.SetPreferredMinSize(new Size(360, 240));
            view.TryResizeView(new Size(width, Math.Max(240, Math.Ceiling(content.DesiredSize.Height))));
        }

        private static void SetWindowColors()
        {
            var titleBar = ApplicationView.GetForCurrentView().TitleBar;
            titleBar.BackgroundColor = Colors.Black;
            titleBar.ForegroundColor = Colors.White;
            titleBar.ButtonBackgroundColor = Colors.Black;
            titleBar.ButtonForegroundColor = Colors.White;
            titleBar.InactiveBackgroundColor = Colors.Black;
            titleBar.InactiveForegroundColor = Colors.White;
            titleBar.ButtonInactiveBackgroundColor = Colors.Black;
            titleBar.ButtonInactiveForegroundColor = Colors.White;
        }
    }

    internal sealed class Transfer
    {
        private static readonly HttpClient Client = new HttpClient();
        private readonly ShareOperation _operation;
        private readonly IReadOnlyList<IStorageItem> _selectedItems;
        private readonly Guid _group = Guid.NewGuid();
        private readonly ShareView _view = new ShareView();
        private readonly TextBlock _status;
        private readonly ProgressBar _progress;
        private readonly TextBlock _percentage;
        private readonly List<ulong> _sizes = new List<ulong>();
        private readonly List<string> _failures = new List<string>();
        private double _totalBytes;
        private double _confirmedBytes;
        private IReadOnlyList<StorageFile> _files;
        private int _uploaded;
        private int _failed;

        internal StackPanel Panel { get; } = new StackPanel();

        internal Transfer(ShareOperation operation)
        {
            _operation = operation;
            _status = _view.Status;
            _progress = _view.UploadProgress;
            _percentage = _view.Percentage;
            Panel.Children.Add(_view);
            _view.Loaded += (s, e) => App.FitWindowToContent(_view);
            _view.DoneButton.Click += (s, e) =>
            {
                try
                {
                    if (operation != null) operation.ReportCompleted();
                    else Application.Current.Exit();
                }
                catch (Exception error)
                {
                    ActivationError.Report(error, null, message =>
                    {
                        _status.Text = "Couldn’t close the transfer. Close this window to finish. " + message;
                        _view.StatusRow.Visibility = Visibility.Visible;
                    });
                }
            };
            _view.CopyLinkButton.Click += (s, e) =>
            {
                try
                {
                    var content = new DataPackage();
                    content.SetText(_view.ShareLink.Text);
                    Clipboard.SetContent(content);
                    Clipboard.Flush();
                    _view.CopyLinkButton.Content = "Copied!";
                }
                catch (Exception)
                {
                    _view.CopyLinkButton.Content = "Try copying again";
                    _status.Text = "Couldn’t copy the link. Select the share link to copy it manually.";
                    _view.StatusRow.Visibility = Visibility.Visible;
                }
            };
        }

        internal Transfer(ShareOperation operation, IReadOnlyList<IStorageItem> items) : this(operation)
        {
            _selectedItems = items;
        }

        internal async Task StartAsync()
        {
            try
            {
                _status.Text = "Reading selected files…";
                _operation?.ReportStarted();
                var items = _selectedItems ?? await _operation.Data.GetStorageItemsAsync();
                _files = items.OfType<StorageFile>().ToList();
                if (_files.Count == 0 || _files.Count != items.Count)
                    throw new InvalidOperationException("Select individual files in File Explorer.");
                if (_files.Select(f => f.Name).Distinct(StringComparer.OrdinalIgnoreCase).Count() != _files.Count)
                    throw new InvalidOperationException(
                        "Two selected files have the same name. Rename one before sharing them together.");
                _operation?.ReportDataRetrieved();
                foreach (var file in _files)
                {
                    var properties = await file.GetBasicPropertiesAsync();
                    _sizes.Add(properties.Size);
                    _totalBytes += properties.Size;
                }

                if (!await UploadPrivacy.EnsureConsentAsync())
                {
                    if (_operation != null) _operation.ReportCompleted();
                    else Application.Current.Exit();
                    return;
                }
                _progress.IsIndeterminate = false;
                ShowProgress(0);
            }
            catch (Exception ex)
            {
                if (_operation != null) _operation.ReportError(ex.Message);
                else
                {
                    _view.Heading.Text = "Unable to share";
                    _view.Subtitle.Text = ex.Message;
                    _view.StateIcon.Glyph = "\uE7BA";
                    _progress.Visibility = Visibility.Collapsed;
                    _view.StatusRow.Visibility = Visibility.Collapsed;
                    _view.Actions.Visibility = Visibility.Visible;
                    _view.CopyLinkButton.Visibility = Visibility.Collapsed;
                    _view.CopyColumn.Width = new GridLength(0);
                    _view.Actions.ColumnSpacing = 0;
                    App.FitWindowToContent(_view);
                }

                return;
            }

            await UploadAsync();
        }

        private async Task UploadAsync()
        {
            for (var index = 0; index < _files.Count; index++)
            {
                var file = _files[index];
                var fileSize = _sizes[index];
                var error = await UploadRetry.RunAsync(async attempt =>
                {
                    _status.Text = attempt == 0
                        ? $"Uploading {index + 1} of {_files.Count} · {file.Name}"
                        : $"Retrying {file.Name} · retry 1 of 1";
                    using (var stream = await file.OpenReadAsync())
                    using (var form = new HttpMultipartFormDataContent())
                    using (var progressLifetime = new CancellationTokenSource())
                    {
                        form.Add(new HttpStreamContent(stream), "file", file.Name);
                        // Ignore notifications queued after this attempt has finished.
                        var progressToken = progressLifetime.Token;
                        var updates = new Progress<HttpProgress>(p =>
                        {
                            if (progressToken.IsCancellationRequested) return;
                            try
                            {
                                var fraction = p.TotalBytesToSend.GetValueOrDefault() > 0
                                    ? Math.Min(1, (double)p.BytesSent / p.TotalBytesToSend.Value)
                                    : Math.Min(1, p.BytesSent / Math.Max(1d, fileSize));
                                ShowProgress(fileSize * fraction);
                            }
                            catch (Exception)
                            {
                                // The view can close before its queued progress notification runs.
                                // Completion is still observed by the awaited upload task.
                            }
                        });
                        try
                        {
                            using (var response = await Client
                                       .PostAsync(new Uri($"https://snapcopy.cc/api/upload/{_group:D}"), form)
                                       .AsTask(progressToken, updates))
                            {
                                response.EnsureSuccessStatusCode();
                                var receipt =
                                    Windows.Data.Json.JsonObject.Parse(await response.Content.ReadAsStringAsync());
                                if (string.IsNullOrEmpty(receipt.GetNamedString("encFilename")))
                                    throw new InvalidOperationException(
                                        "Snap Copy returned an incomplete upload receipt.");
                            }
                        }
                        finally
                        {
                            progressLifetime.Cancel();
                            ShowProgress(0);
                        }
                    }
                });

                if (error == null)
                {
                    _confirmedBytes += fileSize;
                    _uploaded++;
                }
                else
                {
                    _failed++;
                    _failures.Add($"{file.Name}: {error.Message}");
                    _view.FailureDetails.Text = string.Join("\n", _failures);
                    _view.FailureDetails.Visibility = Visibility.Visible;
                }

                ShowProgress(0);
            }

            ShowResult();
        }

        private void ShowResult()
        {
            _progress.IsIndeterminate = false;
            _progress.Visibility = Visibility.Collapsed;
            _percentage.Visibility = Visibility.Collapsed;
            _view.Heading.Text = _uploaded > 0 ? "Ready to share" : "Upload failed";
            _view.Subtitle.Text = _uploaded > 0
                ? $"{_uploaded} {(_uploaded == 1 ? "file" : "files")} uploaded. Scan the QR code to download."
                : "We couldn’t upload your files.";
            _view.StateIcon.Glyph = _uploaded > 0 ? "\uE73E" : "\uE7BA";
            _status.Text = _failed > 0
                ? $"{_failed} {(_failed == 1 ? "file" : "files")} failed after one retry. Share {(_failed == 1 ? "it" : "them")} again to retry."
                : "";
            _view.StatusRow.Visibility = _failed > 0 ? Visibility.Visible : Visibility.Collapsed;
            _view.Actions.Visibility = Visibility.Visible;
            _view.CopyLinkButton.Visibility = _uploaded > 0 ? Visibility.Visible : Visibility.Collapsed;
            _view.CopyColumn.Width = _uploaded > 0 ? new GridLength(1, GridUnitType.Star) : new GridLength(0);
            if (_uploaded == 0)
            {
                _view.Actions.ColumnSpacing = 0;
                App.FitWindowToContent(_view);
                return;
            }

            var link = $"https://snapcopy.cc/download/{_group:D}";
            _view.ShareLink.Text = link;
            _view.ShareContent.Visibility = Visibility.Visible;
            try
            {
                _view.QrHost.Child = CreateQr(link);
            }
            catch (Exception)
            {
                _view.QrSection.Visibility = Visibility.Collapsed;
                _view.Subtitle.Text = $"{_uploaded} {(_uploaded == 1 ? "file" : "files")} uploaded. Copy the link to share {(_uploaded == 1 ? "it" : "them")}.";
                _status.Text = "Files uploaded. Couldn’t display the QR code; use Copy link to share them.";
                _view.StatusRow.Visibility = Visibility.Visible;
            }
            App.FitWindowToContent(_view);
        }

        private void ShowProgress(double currentBytes)
        {
            var fraction = _totalBytes > 0
                ? (_confirmedBytes + currentBytes) / _totalBytes
                : (double)_uploaded / _files.Count;
            var value = _uploaded == _files.Count ? 100 : Math.Min(99, (int)(fraction * 100));
            _progress.Value = value;
            _percentage.Text = $"{value}%";
        }

        private static Image CreateQr(string link)
        {
            using (var generator = new QRCodeGenerator())
            using (var data = generator.CreateQrCode(link, QRCodeGenerator.ECCLevel.M))
            {
                const int scale = 6;
                var modules = data.ModuleMatrix;
                var size = modules.Count * scale;
                var pixels = new byte[size * size * 4];
                for (var y = 0; y < size; y++)
                {
                    for (var x = 0; x < size; x++)
                    {
                        var shade = modules[y / scale][x / scale] ? (byte)0 : (byte)255;
                        var offset = (y * size + x) * 4;
                        pixels[offset] = pixels[offset + 1] = pixels[offset + 2] = shade;
                        pixels[offset + 3] = 255;
                    }
                }

                var bitmap = new WriteableBitmap(size, size);
                using (var output = bitmap.PixelBuffer.AsStream())
                    output.Write(pixels, 0, pixels.Length);
                bitmap.Invalidate();
                return new Image
                    { Source = bitmap, Width = size, Height = size, HorizontalAlignment = HorizontalAlignment.Left };
            }
        }
    }
}
