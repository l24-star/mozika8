using System.Windows;
using System.Windows.Media;

namespace Mozika8
{
    public static class Theme
    {
        public static void Apply(string theme)
        {
            bool dark = theme != "light";

            Set("BgBrush", dark ? "#070C1B" : "#F4F8FF");
            Set("SurfaceBrush", dark ? "#0B1430" : "#FFFFFF");
            Set("Surface2Brush", dark ? "#101E3F" : "#EDF3FF");
            Set("BorderBrush", dark ? "#22375F" : "#D7E1F5");
            Set("TextBrush", dark ? "#EFF4FF" : "#0B1733");
            Set("MutedBrush", dark ? "#93A7CC" : "#5A6C8C");
            Set("HoverBrush", dark ? "#16274D" : "#E6EFFF");

            // Brand accents (blue / cyan / violet)
            Set("AccentBrush", dark ? "#5B95FF" : "#2F6BFF");
            Set("AccentDeepBrush", dark ? "#2F6BFF" : "#1F4FD1");
            Set("CyanBrush", "#22D3EE");
            Set("VioletBrush", "#8B5CF6");
            Set("OkBrush", "#34D399");
            Set("WarnBrush", "#FBBF24");
            Set("DangerBrush", "#FB7185");
            Set("PreviewBrush", "#22D3EE");
            Set("MissingBrush", "#FB7185");

            // Legacy key names: the whole UI used these for the accent.
            Set("RedBrush", dark ? "#5B95FF" : "#2F6BFF");
            Set("RedDarkBrush", dark ? "#7C6BFF" : "#5B4BFF");

            Gradient("AccentGradient",
                dark ? "#2F6BFF" : "#2F6BFF",
                dark ? "#7C5BFF" : "#6D4BFF",
                dark ? "#22D3EE" : "#0EA5E9");
            Gradient("AccentGradientSoft",
                dark ? "#1B2E5C" : "#DCE8FF",
                dark ? "#232B63" : "#E9E4FF");
            Gradient("WindowBg",
                dark ? "#05091A" : "#F8FBFF",
                dark ? "#0A1434" : "#EEF4FF",
                dark ? "#0A1028" : "#E7EEFF");

            Radial("GlowBlue", dark ? "#3A2F6BFF" : "#225B95FF");
            Radial("GlowViolet", dark ? "#3322D3EE" : "#14A78BFA");
        }

        private static void Set(string key, string hex)
        {
            var brush = new SolidColorBrush((Color)ColorConverter.ConvertFromString(hex));
            brush.Freeze();
            Application.Current.Resources[key] = brush;
        }

        private static void Gradient(string key, params string[] hexes)
        {
            var brush = new LinearGradientBrush
            {
                StartPoint = new Point(0, 0),
                EndPoint = new Point(1, 1)
            };
            for (int i = 0; i < hexes.Length; i++)
            {
                brush.GradientStops.Add(new GradientStop(
                    (Color)ColorConverter.ConvertFromString(hexes[i]),
                    hexes.Length == 1 ? 0 : (double)i / (hexes.Length - 1)));
            }
            brush.Freeze();
            Application.Current.Resources[key] = brush;
        }

        private static void Radial(string key, string hex)
        {
            var brush = new RadialGradientBrush
            {
                Center = new Point(0.5, 0.5),
                GradientOrigin = new Point(0.5, 0.5),
                RadiusX = 0.5,
                RadiusY = 0.5
            };
            brush.GradientStops.Add(new GradientStop((Color)ColorConverter.ConvertFromString(hex), 0));
            brush.GradientStops.Add(new GradientStop(Colors.Transparent, 1));
            brush.Freeze();
            Application.Current.Resources[key] = brush;
        }

        public static Brush Brush(string key)
        {
            return Application.Current.Resources[key] as Brush ?? Brushes.Transparent;
        }
    }
}
