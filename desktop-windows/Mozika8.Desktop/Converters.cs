using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Windows.Data;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Mozika8
{
    public class ArtworkBrushConverter : IValueConverter
    {
        private static readonly Dictionary<string, ImageBrush> Cache = new();

        public object Convert(object value, Type targetType, object parameter, CultureInfo culture)
        {
            var path = value as string;
            if (string.IsNullOrWhiteSpace(path)) return null;

            lock (Cache)
            {
                if (Cache.TryGetValue(path, out var cached)) return cached;
            }

            try
            {
                var bmp = new BitmapImage();
                bmp.BeginInit();
                Uri uri;
                if (path.StartsWith("http", StringComparison.OrdinalIgnoreCase))
                {
                    uri = new Uri(path);
                    bmp.CacheOption = BitmapCacheOption.OnDemand;
                }
                else if (path.StartsWith("file://", StringComparison.OrdinalIgnoreCase))
                {
                    uri = new Uri(path);
                    bmp.CacheOption = BitmapCacheOption.OnLoad;
                }
                else
                {
                    if (!File.Exists(path)) return null;
                    uri = new Uri(Path.GetFullPath(path));
                    bmp.CacheOption = BitmapCacheOption.OnLoad;
                }
                bmp.UriSource = uri;
                bmp.DecodePixelWidth = 320;
                bmp.EndInit();

                var brush = new ImageBrush(bmp) { Stretch = Stretch.UniformToFill };
                if (bmp.CanFreeze) brush.Freeze();
                lock (Cache) { Cache[path] = brush; }
                return brush;
            }
            catch
            {
                return null;
            }
        }

        public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture)
            => throw new NotSupportedException();
    }

    public class FavoriteGlyphConverter : IValueConverter
    {
        public object Convert(object value, Type targetType, object parameter, CultureInfo culture)
            => value is bool b && b ? "♥" : "♡";

        public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture)
            => throw new NotSupportedException();
    }
}
