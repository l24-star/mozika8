using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;

namespace Mozika8
{
    public static class Dialogs
    {
        private sealed class Shell
        {
            public Window Window;
            public ContentControl Host;
        }

        public static string Prompt(Window owner, string title, string label, string initial = "")
        {
            string result = null;
            var shell = CreateShell(owner, title, 420);

            var panel = new StackPanel();
            panel.Children.Add(new TextBlock
            {
                Text = label,
                Foreground = Theme.Brush("MutedBrush"),
                FontSize = 12,
                Margin = new Thickness(0, 0, 0, 8)
            });

            var box = new TextBox
            {
                Text = initial,
                Style = (Style)Application.Current.Resources["Field"],
                Margin = new Thickness(0, 0, 0, 16)
            };
            panel.Children.Add(box);

            var row = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right
            };
            var cancel = new Button
            {
                Content = "Cancel",
                Style = (Style)Application.Current.Resources["Ghost"],
                Margin = new Thickness(0, 0, 8, 0),
                MinWidth = 84
            };
            var ok = new Button
            {
                Content = "Save",
                Style = (Style)Application.Current.Resources["Primary"],
                MinWidth = 84
            };
            cancel.Click += (_, __) => shell.Window.Close();
            ok.Click += (_, __) => { result = box.Text; shell.Window.Close(); };
            box.KeyDown += (_, e) =>
            {
                if (e.Key == Key.Enter) { result = box.Text; shell.Window.Close(); }
            };
            row.Children.Add(cancel);
            row.Children.Add(ok);
            panel.Children.Add(row);

            shell.Host.Content = panel;
            shell.Window.Loaded += (_, __) => { box.Focus(); box.SelectAll(); };
            shell.Window.ShowDialog();
            return result;
        }

        public static bool Confirm(Window owner, string title, string message, string confirmLabel = "Delete")
        {
            bool confirmed = false;
            var shell = CreateShell(owner, title, 440);

            var panel = new StackPanel();
            panel.Children.Add(new TextBlock
            {
                Text = message,
                TextWrapping = TextWrapping.Wrap,
                Foreground = Theme.Brush("MutedBrush"),
                FontSize = 13,
                LineHeight = 20,
                Margin = new Thickness(0, 0, 0, 20)
            });

            var row = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right
            };
            var cancel = new Button
            {
                Content = "Cancel",
                Style = (Style)Application.Current.Resources["Ghost"],
                Margin = new Thickness(0, 0, 8, 0),
                MinWidth = 84
            };
            var ok = new Button
            {
                Content = confirmLabel,
                Style = (Style)Application.Current.Resources["Primary"],
                MinWidth = 84
            };
            cancel.Click += (_, __) => shell.Window.Close();
            ok.Click += (_, __) => { confirmed = true; shell.Window.Close(); };
            row.Children.Add(cancel);
            row.Children.Add(ok);
            panel.Children.Add(row);

            shell.Host.Content = panel;
            shell.Window.ShowDialog();
            return confirmed;
        }

        public static void Info(Window owner, string title, string message)
        {
            var shell = CreateShell(owner, title, 500);
            var panel = new StackPanel();
            panel.Children.Add(new TextBlock
            {
                Text = message,
                TextWrapping = TextWrapping.Wrap,
                Foreground = Theme.Brush("MutedBrush"),
                FontSize = 12.5,
                LineHeight = 19,
                Margin = new Thickness(0, 0, 0, 18)
            });
            var row = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
            var ok = new Button
            {
                Content = "Got it",
                Style = (Style)Application.Current.Resources["Primary"],
                MinWidth = 96
            };
            ok.Click += (_, __) => shell.Window.Close();
            row.Children.Add(ok);
            panel.Children.Add(row);
            shell.Host.Content = panel;
            shell.Window.ShowDialog();
        }

        /// <summary>Headless check used by --selftest: the content host must accept content.</summary>
        internal static bool Verify()
        {
            try
            {
                var shell = CreateShell(null, "Test", 400);
                shell.Host.Content = new TextBlock { Text = "ok" };
                shell.Window.Close();
                return true;
            }
            catch { return false; }
        }

        private static Shell CreateShell(Window owner, string title, double width)
        {
            var window = new Window
            {
                Owner = owner,
                Title = title,
                Width = width,
                SizeToContent = SizeToContent.Height,
                WindowStyle = WindowStyle.None,
                AllowsTransparency = true,
                Background = Brushes.Transparent,
                WindowStartupLocation = owner != null
                    ? WindowStartupLocation.CenterOwner
                    : WindowStartupLocation.CenterScreen,
                ShowInTaskbar = false,
                ResizeMode = ResizeMode.NoResize,
                FontFamily = new FontFamily("Segoe UI"),
                Opacity = 0
            };

            var border = new Border
            {
                Background = Theme.Brush("SurfaceBrush"),
                BorderBrush = Theme.Brush("BorderBrush"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(18),
                Padding = new Thickness(22, 18, 22, 20),
                Effect = new System.Windows.Media.Effects.DropShadowEffect
                {
                    Color = Colors.Black,
                    BlurRadius = 34,
                    ShadowDepth = 8,
                    Opacity = 0.45
                }
            };
            border.MouseLeftButtonDown += (_, e) =>
            {
                if (e.ButtonState == MouseButtonState.Pressed) { try { window.DragMove(); } catch { } }
            };

            var panel = new StackPanel();
            panel.Children.Add(new TextBlock
            {
                Text = title,
                Foreground = Theme.Brush("TextBrush"),
                FontSize = 17,
                FontWeight = FontWeights.SemiBold,
                Margin = new Thickness(0, 0, 0, 4)
            });
            panel.Children.Add(new Border
            {
                Height = 2,
                Width = 46,
                HorizontalAlignment = HorizontalAlignment.Left,
                CornerRadius = new CornerRadius(1),
                Background = Theme.Brush("AccentGradient"),
                Margin = new Thickness(0, 0, 0, 14)
            });

            var host = new ContentControl { Content = null };
            panel.Children.Add(host);
            border.Child = panel;
            window.Content = border;

            window.PreviewKeyDown += (_, e) =>
            {
                if (e.Key == Key.Escape) window.Close();
            };

            window.Loaded += (_, __) =>
            {
                var slide = new TranslateTransform(0, 12);
                border.RenderTransform = slide;
                var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
                window.BeginAnimation(Window.OpacityProperty,
                    new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(160)));
                slide.BeginAnimation(TranslateTransform.YProperty,
                    new DoubleAnimation(12, 0, TimeSpan.FromMilliseconds(200)) { EasingFunction = ease });
            };

            return new Shell { Window = window, Host = host };
        }
    }
}
