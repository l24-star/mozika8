using System;
using System.Collections.ObjectModel;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Mozika8
{
    public class Track
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string Title { get; set; } = "Untitled";
        public string Artist { get; set; } = "";
        public string Album { get; set; } = "";
        public string Artwork { get; set; } = "";
        public string Path { get; set; } = "";
        public long DurationMs { get; set; }
        public string Source { get; set; } = "local";
        /// <summary>True when the file is an official 30-second preview, not the full song.</summary>
        public bool Preview { get; set; }
        public long AddedAt { get; set; } = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();

        [JsonIgnore] public bool IsFavorite { get; set; }
        [JsonIgnore] public bool IsCurrent { get; set; }
        [JsonIgnore] public bool IsMissing { get; set; }
        [JsonIgnore] public bool IsPreview => Preview;
        [JsonIgnore] public string BadgeText => Preview ? "PREVIEW" : "";

        [JsonIgnore]
        public string Subtitle => string.Join(" · ", new[]
        {
            string.IsNullOrWhiteSpace(Artist) ? "Unknown artist" : Artist,
            TimeText,
            Preview ? "preview" : "",
            IsMissing ? "file missing" : ""
        }.Where(s => !string.IsNullOrWhiteSpace(s)));

        [JsonIgnore]
        public string TimeText
        {
            get
            {
                if (DurationMs <= 0) return "";
                var t = TimeSpan.FromMilliseconds(DurationMs);
                return $"{(int)t.TotalMinutes}:{t.Seconds:00}";
            }
        }
    }

    public class Playlist
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string Name { get; set; } = "New playlist";
        public List<string> TrackIds { get; set; } = new();
        public long CreatedAt { get; set; } = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();

        [JsonIgnore] public string CountText => $"{TrackIds.Count} track(s)";

        public bool Move(string trackId, int delta)
        {
            var index = TrackIds.IndexOf(trackId);
            if (index < 0) return false;
            var target = index + delta;
            if (target < 0 || target >= TrackIds.Count) return false;
            TrackIds.RemoveAt(index);
            TrackIds.Insert(target, trackId);
            return true;
        }
    }

    public class Prefs
    {
        public string Theme { get; set; } = "dark";
        public long LastSync { get; set; }
    }

    public class LibraryState
    {
        public List<Track> Tracks { get; set; } = new();
        public List<string> Favorites { get; set; } = new();
        public List<string> History { get; set; } = new();
        public List<Playlist> Playlists { get; set; } = new();
        public Prefs Prefs { get; set; } = new();
    }

    public static class LibraryStore
    {
        private static readonly object Gate = new();
        private static string _dir;

        public static ObservableCollection<Track> Tracks { get; } = new();
        public static HashSet<string> Favorites { get; } = new();
        public static List<string> History { get; } = new();
        public static ObservableCollection<Playlist> Playlists { get; } = new();
        public static Prefs Prefs { get; private set; } = new();

        public static event Action Changed;
        public static event Action<string> Notified;

        public static void Init()
        {
            _dir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
                "MOZIKA 8");
            Directory.CreateDirectory(_dir);
            var file = Path.Combine(_dir, "library.json");
            if (!File.Exists(file)) return;

            try
            {
                var json = File.ReadAllText(file);
                var state = JsonSerializer.Deserialize<LibraryState>(json) ?? new LibraryState();
                Tracks.Clear();
                foreach (var t in state.Tracks.Where(t => !string.IsNullOrWhiteSpace(t.Path)))
                {
                    // Older builds stored the full-song length for 30-second
                    // preview files. Repair those entries on load.
                    if (!t.Preview && t.Source == "download" && t.DurationMs > 0 && t.DurationMs <= 31000)
                        t.Preview = true;
                    t.IsFavorite = state.Favorites.Contains(t.Id);
                    Tracks.Add(t);
                }
                Favorites.Clear();
                foreach (var f in state.Favorites) Favorites.Add(f);
                History.Clear();
                History.AddRange(state.History.Where(id => Tracks.Any(t => t.Id == id)));
                Playlists.Clear();
                foreach (var p in state.Playlists) Playlists.Add(p);
                Prefs = state.Prefs ?? new Prefs();
            }
            catch (Exception ex)
            {
                Notified?.Invoke("Could not read the library: " + ex.Message);
            }

            ValidateFiles();
        }

        public static string DataDir => _dir ?? "";

        public static void Save()
        {
            try
            {
                var state = new LibraryState
                {
                    Tracks = Tracks.ToList(),
                    Favorites = Favorites.ToList(),
                    History = History.ToList(),
                    Playlists = Playlists.ToList(),
                    Prefs = Prefs
                };
                var json = JsonSerializer.Serialize(state, new JsonSerializerOptions
                {
                    WriteIndented = true,
                    DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull
                });
                var file = Path.Combine(_dir, "library.json");
                var tmp = file + ".tmp";
                File.WriteAllText(tmp, json);
                for (int attempt = 0; attempt < 8; attempt++)
                {
                    try
                    {
                        File.Move(tmp, file, true);
                        return;
                    }
                    catch (UnauthorizedAccessException) { System.Threading.Thread.Sleep(200); }
                    catch (IOException) { System.Threading.Thread.Sleep(200); }
                }

                File.Copy(tmp, file, true);
                File.Delete(tmp);
            }
            catch (Exception ex)
            {
                Notified?.Invoke("Could not save the library: " + ex.Message);
            }
        }

        public static Track ById(string id) => Tracks.FirstOrDefault(t => t.Id == id);

        /// <summary>
        /// Keeps the library in sync with the disk. Network / missing files are
        /// marked and can no longer be reported as playable.
        /// </summary>
        public static int ValidateFiles()
        {
            int missing = 0;
            foreach (var t in Tracks)
            {
                bool gone = false;
                try
                {
                    if (!string.IsNullOrWhiteSpace(t.Path) &&
                        !t.Path.StartsWith("http", StringComparison.OrdinalIgnoreCase))
                    {
                        gone = !File.Exists(t.Path);
                    }
                }
                catch { gone = true; }
                if (t.IsMissing != gone) t.IsMissing = gone;
                if (gone) missing++;
            }
            return missing;
        }

        public static bool AddTrack(Track track)
        {
            lock (Gate)
            {
                if (Tracks.Any(t => string.Equals(t.Path, track.Path, StringComparison.OrdinalIgnoreCase)))
                    return false;
                track.IsFavorite = Favorites.Contains(track.Id);
                Tracks.Insert(0, track);
            }
            Save();
            CloudSync.MarkDirty();
            Raise();
            return true;
        }

        public static void RemoveTrack(string id)
        {
            var t = ById(id);
            if (t != null) Tracks.Remove(t);
            Favorites.Remove(id);
            History.RemoveAll(x => x == id);
            foreach (var p in Playlists) p.TrackIds.RemoveAll(x => x == id);
            Save();
            CloudSync.MarkDirty();
            Raise();
        }

        public static bool ToggleFavorite(string id)
        {
            bool now = !Favorites.Contains(id);
            if (now) Favorites.Add(id); else Favorites.Remove(id);
            var t = ById(id);
            if (t != null) t.IsFavorite = now;
            Save();
            CloudSync.MarkDirty();
            Raise();
            return now;
        }

        public static void Touch(string id)
        {
            if (ById(id) == null) return;
            History.RemoveAll(x => x == id);
            History.Insert(0, id);
            if (History.Count > 120) History.RemoveRange(120, History.Count - 120);
            Save();
        }

        public static Playlist CreatePlaylist(string name)
        {
            var p = new Playlist { Name = string.IsNullOrWhiteSpace(name) ? "New playlist" : name.Trim() };
            Playlists.Insert(0, p);
            Save();
            CloudSync.MarkDirty();
            Raise();
            return p;
        }

        public static void DeletePlaylist(string id)
        {
            var p = Playlists.FirstOrDefault(x => x.Id == id);
            if (p != null) Playlists.Remove(p);
            Save();
            CloudSync.MarkDirty();
            Raise();
        }

        public static bool AddToPlaylist(string playlistId, string trackId)
        {
            var p = Playlists.FirstOrDefault(x => x.Id == playlistId);
            if (p == null || p.TrackIds.Contains(trackId)) return false;
            if (ById(trackId) == null) return false;
            p.TrackIds.Add(trackId);
            Save();
            CloudSync.MarkDirty();
            Raise();
            return true;
        }

        public static void RemoveFromPlaylist(string playlistId, string trackId)
        {
            var p = Playlists.FirstOrDefault(x => x.Id == playlistId);
            if (p == null) return;
            p.TrackIds.Remove(trackId);
            Save();
            CloudSync.MarkDirty();
            Raise();
        }

        public static bool MoveInPlaylist(string playlistId, string trackId, int delta)
        {
            var p = Playlists.FirstOrDefault(x => x.Id == playlistId);
            if (p == null || !p.Move(trackId, delta)) return false;
            Save();
            CloudSync.MarkDirty();
            Raise();
            return true;
        }

        public static void SetTheme(string theme)
        {
            Prefs.Theme = theme;
            Save();
            CloudSync.MarkDirty();
        }

        public static void Raise() => Changed?.Invoke();

        public static void Notify(string message) => Notified?.Invoke(message);

        public static long StorageBytes()
        {
            long total = 0;
            foreach (var t in Tracks)
            {
                try
                {
                    if (string.IsNullOrWhiteSpace(t.Path)) continue;
                    if (t.Path.StartsWith("http", StringComparison.OrdinalIgnoreCase)) continue;
                    var p = t.Path.StartsWith("file://", StringComparison.OrdinalIgnoreCase)
                        ? new Uri(t.Path).LocalPath
                        : t.Path;
                    if (File.Exists(p)) total += new FileInfo(p).Length;
                }
                catch { }
            }
            return total;
        }
    }
}
