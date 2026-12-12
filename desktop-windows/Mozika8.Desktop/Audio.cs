using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Media;
using System.Windows.Threading;

namespace Mozika8
{
    /// <summary>Native Windows audio engine built on Media Foundation (WPF MediaPlayer).</summary>
    public static class Audio
    {
        private static readonly MediaPlayer Mp = new MediaPlayer();
        private static readonly DispatcherTimer Timer;

        public static List<Track> Queue { get; private set; } = new();
        public static int Index { get; private set; } = -1;
        public static Track Current { get; private set; }
        public static bool Shuffle { get; private set; }
        /// <summary>0 = off, 1 = repeat all, 2 = repeat one</summary>
        public static int Repeat { get; private set; }

        public static event Action Changed;

        private static int _failures;

        static Audio()
        {
            Mp.MediaEnded += (_, __) => OnEnded();
            Mp.MediaFailed += (_, e) =>
            {
                _playing = false;
                var name = Current?.Title ?? "this track";
                LibraryStore.Notify("Could not play \"" + name + "\": " +
                    Friendly(e.ErrorException));
                Changed?.Invoke();

                // Never bounce forever inside a queue of unplayable files.
                if (Queue.Count > 1 && _failures < Queue.Count - 1)
                {
                    _failures++;
                    Next(auto: true);
                }
            };
            Mp.MediaOpened += (_, __) =>
            {
                _failures = 0;
                // The player knows the real length of the file (a 30-second
                // preview is 0:30, never the full song length from a catalog).
                try
                {
                    var d = Duration;
                    if (Current != null && d.TotalMilliseconds > 500)
                    {
                        var ms = (long)d.TotalMilliseconds;
                        if (Math.Abs(Current.DurationMs - ms) > 900)
                        {
                            Current.DurationMs = ms;
                            if (Current.Preview && ms > 35000) Current.Preview = false;
                            LibraryStore.Save();
                        }
                    }
                }
                catch { }
                Changed?.Invoke();
            };

            Timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(400) };
            Timer.Tick += (_, __) => Changed?.Invoke();
            Timer.Start();
        }

        private static string Friendly(Exception ex)
        {
            var m = ex?.Message;
            if (string.IsNullOrWhiteSpace(m)) return "unsupported or offline file";
            if (m.Contains("0xC00D")) return "the file is missing or uses a codec Windows cannot play";
            return m.Length > 160 ? m[..160] : m;
        }

        public static bool IsPlaying => Mp.Source != null && _playing;
        private static bool _playing;

        public static TimeSpan Position => Mp.Position;

        public static TimeSpan Duration
        {
            get
            {
                try
                {
                    if (Mp.NaturalDuration.HasTimeSpan && Mp.NaturalDuration.TimeSpan.TotalMilliseconds > 0)
                        return Mp.NaturalDuration.TimeSpan;
                }
                catch { }
                return Current != null && Current.DurationMs > 0
                    ? TimeSpan.FromMilliseconds(Current.DurationMs)
                    : TimeSpan.Zero;
            }
        }

        public static double Volume
        {
            get => Mp.Volume;
            set => Mp.Volume = Math.Clamp(value, 0, 1);
        }

        public static void PlayQueue(IEnumerable<Track> tracks, int index)
        {
            Queue = tracks.ToList();
            if (Queue.Count == 0) return;
            Index = Math.Clamp(index, 0, Queue.Count - 1);
            _failures = 0;
            OpenCurrent();
        }

        public static void PlayExternal(Hit hit)
        {
            if (hit == null || string.IsNullOrWhiteSpace(hit.PreviewUrl))
            {
                LibraryStore.Notify("No playable audio for this result.");
                return;
            }
            var t = new Track
            {
                Id = "ext:" + (string.IsNullOrWhiteSpace(hit.Id) ? Guid.NewGuid().ToString() : hit.Id),
                Title = hit.Title,
                Artist = hit.Artist,
                Album = hit.Album,
                Artwork = hit.Artwork,
                Path = hit.PreviewUrl,
                Source = hit.Direct ? "link" : "preview",
                Preview = hit.IsPreview,
                DurationMs = hit.DurationMs
            };
            Queue = new List<Track> { t };
            Index = 0;
            _failures = 0;
            OpenCurrent();
        }

        private static void OpenCurrent()
        {
            Current = Queue.ElementAtOrDefault(Index);
            if (Current == null) return;

            if (!IsNetwork(Current.Path) && !File.Exists(Current.Path))
            {
                Current.IsMissing = true;
                LibraryStore.Notify("\"" + Current.Title + "\" is missing from disk. Remove it or import it again.");
                _playing = false;
                Changed?.Invoke();
                return;
            }

            try
            {
                Uri uri = IsNetwork(Current.Path)
                    ? new Uri(Current.Path)
                    : new Uri(Path.GetFullPath(Current.Path));

                Mp.Open(uri);
                Mp.Play();
                _playing = true;
                if (!Current.Id.StartsWith("ext:")) LibraryStore.Touch(Current.Id);
                Changed?.Invoke();
            }
            catch (Exception ex)
            {
                _playing = false;
                LibraryStore.Notify("Could not play this track: " + Friendly(ex));
                Changed?.Invoke();
            }
        }

        private static bool IsNetwork(string path) =>
            !string.IsNullOrWhiteSpace(path) && path.StartsWith("http", StringComparison.OrdinalIgnoreCase);

        public static void Toggle()
        {
            if (Mp.Source == null)
            {
                if (Queue.Count > 0) OpenCurrent();
                return;
            }
            if (_playing)
            {
                Mp.Pause();
                _playing = false;
            }
            else
            {
                Mp.Play();
                _playing = true;
            }
            Changed?.Invoke();
        }

        public static void Next(bool auto = false)
        {
            if (Queue.Count == 0) return;
            if (Index >= Queue.Count - 1)
            {
                if (auto && Repeat == 0)
                {
                    Mp.Stop();
                    _playing = false;
                    Changed?.Invoke();
                    return;
                }
                Index = 0;
            }
            else
            {
                Index++;
            }

            OpenCurrent();
        }

        public static void Prev()
        {
            if (Queue.Count == 0) return;
            if (Position.TotalSeconds > 3)
            {
                Seek(TimeSpan.Zero);
                return;
            }
            Index = Index <= 0 ? Queue.Count - 1 : Index - 1;
            OpenCurrent();
        }

        public static void Seek(TimeSpan position)
        {
            try
            {
                if (position < TimeSpan.Zero) position = TimeSpan.Zero;
                var max = Duration;
                if (max > TimeSpan.Zero && position > max) position = max;
                Mp.Position = position;
            }
            catch { }
            Changed?.Invoke();
        }

        public static void ToggleShuffle()
        {
            Shuffle = !Shuffle;
            Changed?.Invoke();
        }

        public static void CycleRepeat()
        {
            Repeat = (Repeat + 1) % 3;
            Changed?.Invoke();
        }

        public static void Stop()
        {
            Mp.Stop();
            _playing = false;
            Changed?.Invoke();
        }

        private static void OnEnded()
        {
            if (Repeat == 2)
            {
                try { Mp.Position = TimeSpan.Zero; Mp.Play(); _playing = true; } catch { }
                return;
            }
            Next(auto: true);
        }

        public static void SetFavorite(Track t) => LibraryStore.ToggleFavorite(t.Id);

        /// <summary>Short, honest description shown under the player title.</summary>
        public static string StateLabel
        {
            get
            {
                if (Current == null) return "";
                if (Current.IsMissing) return "File missing";
                var dur = Duration;
                var time = dur.TotalSeconds > 0
                    ? $"{(int)dur.TotalMinutes}:{dur.Seconds:00}"
                    : "";
                if (Current.Preview)
                    return "Official preview" + (time.Length > 0 ? "  ·  " + time : "") +
                           "  ·  full track not available";
                if (Current.Source == "link")
                    return "Direct audio" + (time.Length > 0 ? "  ·  " + time : "");
                return time;
            }
        }
    }
}
