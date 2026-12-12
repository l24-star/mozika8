using System;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;

namespace Mozika8
{
    public class DownloadJob : INotifyPropertyChanged
    {
        private int _progress;
        private string _status = "queued";
        private string _message = "Queued";

        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string Title { get; set; } = "";
        public string Artist { get; set; } = "";
        public string Artwork { get; set; } = "";
        public string Url { get; set; } = "";
        public string PageUrl { get; set; } = "";
        public string TrackId { get; set; } = "";
        public bool Preview { get; set; }

        [System.Text.Json.Serialization.JsonIgnore]
        public CancellationTokenSource Cts { get; } = new CancellationTokenSource();

        public int Progress
        {
            get => _progress;
            set { _progress = value; Raise(nameof(Progress)); }
        }

        public string Status
        {
            get => _status;
            set
            {
                _status = value;
                Raise(nameof(Status));
                Raise(nameof(IsDone));
                Raise(nameof(IsFailed));
                Raise(nameof(IsActive));
                Raise(nameof(IsCancelled));
                Raise(nameof(CanCancel));
                Raise(nameof(CanPlay));
            }
        }

        public string Message
        {
            get => _message;
            set { _message = value; Raise(nameof(Message)); }
        }

        public bool IsDone => Status == "done";
        public bool IsFailed => Status == "failed";
        public bool IsCancelled => Status == "cancelled";
        public bool IsActive => Status == "running" || Status == "queued";
        public bool CanCancel => IsActive;
        public bool CanPlay => IsDone && !string.IsNullOrWhiteSpace(TrackId);

        public void Cancel()
        {
            try { Cts.Cancel(); } catch { }
        }

        public event PropertyChangedEventHandler PropertyChanged;
        private void Raise(string name) => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
    }

    public static class Downloader
    {
        private static readonly HttpClient Http = CreateClient();

        private static HttpClient CreateClient()
        {
            var c = new HttpClient { Timeout = TimeSpan.FromMinutes(15) };
            c.DefaultRequestHeaders.UserAgent.ParseAdd("Mozilla/5.0 (Windows NT 10.0; Win64; x64) MOZIKA8/1.1");
            return c;
        }

        public static ObservableCollection<DownloadJob> Jobs { get; } = new();

        public static string MusicFolder =>
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyMusic), "MOZIKA 8");

        public static Task EnqueueAsync(Hit hit)
        {
            var job = new DownloadJob
            {
                Title = string.IsNullOrWhiteSpace(hit.Title) ? "Untitled" : hit.Title,
                Artist = hit.Artist,
                Artwork = hit.Artwork,
                Url = hit.PreviewUrl,
                PageUrl = hit.PageUrl,
                Preview = hit.IsPreview
            };

            if (!hit.CanSave || string.IsNullOrWhiteSpace(job.Url))
            {
                job.Status = "failed";
                job.Message = hit.CanPlay
                    ? "No audio URL for this result"
                    : "This link has no authorized audio file to save";
                Jobs.Insert(0, job);
                LibraryStore.Notify(job.Message + ".");
                return Task.CompletedTask;
            }

            var duplicate = LibraryStore.Tracks.FirstOrDefault(t =>
                string.Equals((t.Title ?? "").Trim(), job.Title.Trim(), StringComparison.OrdinalIgnoreCase) &&
                string.Equals((t.Artist ?? "").Trim(), (job.Artist ?? "").Trim(), StringComparison.OrdinalIgnoreCase));
            if (duplicate != null)
            {
                job.Status = "failed";
                job.Message = "Already in your library";
                Jobs.Insert(0, job);
                LibraryStore.Notify("\"" + job.Title + "\" is already in your library.");
                return Task.CompletedTask;
            }

            if (Jobs.Any(j => j.IsActive &&
                    string.Equals(j.Title, job.Title, StringComparison.OrdinalIgnoreCase) &&
                    string.Equals(j.Artist, job.Artist, StringComparison.OrdinalIgnoreCase)))
            {
                LibraryStore.Notify("That track is already downloading.");
                return Task.CompletedTask;
            }

            Jobs.Insert(0, job);
            return Task.Run(() => RunAsync(job, hit));
        }

        private static string Sanitize(string s)
        {
            var bad = Path.GetInvalidFileNameChars();
            var clean = new string((s ?? "").Select(ch => bad.Contains(ch) ? ' ' : ch).ToArray());
            clean = string.Join(" ", clean.Split(' ', StringSplitOptions.RemoveEmptyEntries));
            if (clean.Length > 90) clean = clean[..90];
            return string.IsNullOrWhiteSpace(clean) ? "MOZIKA 8 track" : clean;
        }

        private static string SizeText(long bytes)
        {
            if (bytes >= 1073741824) return (bytes / 1073741824.0).ToString("0.00") + " GB";
            if (bytes >= 1048576) return (bytes / 1048576.0).ToString("0.0") + " MB";
            return (bytes / 1024.0).ToString("0") + " KB";
        }

        private static string ExtFor(string url, string contentType)
        {
            var path = url.Split('?')[0].ToLowerInvariant();
            foreach (var ext in new[] { "mp3", "m4a", "aac", "wav", "ogg", "oga", "flac", "opus" })
                if (path.EndsWith("." + ext)) return ext;
            var ct = (contentType ?? "").ToLowerInvariant();
            if (ct.Contains("mpeg")) return "mp3";
            if (ct.Contains("mp4") || ct.Contains("m4a")) return "m4a";
            if (ct.Contains("aac")) return "aac";
            if (ct.Contains("flac")) return "flac";
            if (ct.Contains("ogg")) return "ogg";
            if (ct.Contains("wav")) return "wav";
            return "";
        }

        /// <summary>Reads the real container so a mislabelled URL still gets the right extension.</summary>
        private static string SniffExt(string path)
        {
            try
            {
                var head = new byte[12];
                using (var stream = File.OpenRead(path))
                {
                    if (stream.Read(head, 0, head.Length) < 4) return "";
                }
                var ascii = System.Text.Encoding.ASCII.GetString(head);
                if (ascii.StartsWith("ID3")) return "mp3";
                if ((head[0] == 0xFF && (head[1] & 0xE0) == 0xE0)) return "mp3";
                if (head[0] == 0xFF && (head[1] == 0xF1 || head[1] == 0xF9)) return "aac";
                if (ascii.Length >= 8 && ascii.Substring(4, 4) == "ftyp") return "m4a";
                if (ascii.StartsWith("OggS")) return "ogg";
                if (ascii.StartsWith("fLaC")) return "flac";
                if (ascii.StartsWith("RIFF")) return "wav";
            }
            catch { }
            return "";
        }

        private static async Task RunAsync(DownloadJob job, Hit hit)
        {
            string tempPath = null;
            try
            {
                Directory.CreateDirectory(MusicFolder);
                var token = job.Cts.Token;
                Ui(() => { job.Status = "running"; job.Progress = 3; job.Message = "Connecting…"; });

                using var req = new HttpRequestMessage(HttpMethod.Get, job.Url);
                using var res = await Http.SendAsync(req, HttpCompletionOption.ResponseHeadersRead, token);
                if (!res.IsSuccessStatusCode)
                    throw new Exception("Server returned " + (int)res.StatusCode + " " + res.ReasonPhrase);

                var total = res.Content.Headers.ContentLength ?? 0;
                var ext = ExtFor(job.Url, res.Content.Headers.ContentType?.MediaType);

                tempPath = Path.Combine(MusicFolder, ".mozika-" + job.Id + ".part");
                long written = 0;
                var started = DateTime.UtcNow;
                var last = started;
                long lastBytes = 0;

                using (var input = await res.Content.ReadAsStreamAsync(token))
                using (var output = File.Create(tempPath))
                {
                    var buffer = new byte[128 * 1024];
                    int read;
                    while ((read = await input.ReadAsync(buffer, 0, buffer.Length, token)) > 0)
                    {
                        await output.WriteAsync(buffer, 0, read, token);
                        written += read;

                        if ((DateTime.UtcNow - last).TotalMilliseconds > 350)
                        {
                            var secs = Math.Max((DateTime.UtcNow - last).TotalSeconds, 0.001);
                            var speed = (written - lastBytes) / secs;
                            last = DateTime.UtcNow;
                            lastBytes = written;
                            var pct = total > 0 ? (int)(written * 100 / total) : 50;
                            var text = total > 0
                                ? $"{SizeText(written)} / {SizeText(total)}  ·  {SizeText((long)speed)}/s"
                                : $"{SizeText(written)}  ·  {SizeText((long)speed)}/s";
                            Ui(() => { job.Progress = Math.Clamp(pct, 3, 97); job.Message = text; });
                        }
                    }
                }

                token.ThrowIfCancellationRequested();

                if (written < 2048)
                    throw new Exception("The server returned an empty audio file");
                if (total > 0 && written != total)
                    throw new Exception("Download incomplete (" + SizeText(written) + " of " + SizeText(total) + ")");

                var sniffed = SniffExt(tempPath);
                if (string.IsNullOrWhiteSpace(ext)) ext = sniffed;
                if (string.IsNullOrWhiteSpace(ext) || string.IsNullOrWhiteSpace(sniffed))
                    throw new Exception("That link is not a supported audio file (MP3, M4A, AAC, OGG, FLAC, WAV)");

                var fileName = hit.IsPreview
                    ? $"{Sanitize(job.Title)} - {Sanitize(string.IsNullOrWhiteSpace(job.Artist) ? "MOZIKA 8" : job.Artist)} (30s preview).{ext}"
                    : $"{Sanitize(job.Title)} - {Sanitize(string.IsNullOrWhiteSpace(job.Artist) ? "MOZIKA 8" : job.Artist)}.{ext}";
                var finalPath = UniquePath(Path.Combine(MusicFolder, fileName));
                MoveIntoPlace(tempPath, finalPath);
                tempPath = null;

                long duration = 0;
                try
                {
                    using (var tag = TagLib.File.Create(finalPath))
                    {
                        duration = (long)tag.Properties.Duration.TotalMilliseconds;
                        try
                        {
                            tag.Tag.Title = job.Title;
                            tag.Tag.Performers = new[] { string.IsNullOrWhiteSpace(job.Artist) ? "MOZIKA 8" : job.Artist };
                            if (!string.IsNullOrWhiteSpace(hit.Album)) tag.Tag.Album = hit.Album;
                            var art = await FetchArtworkBytesAsync(hit.Artwork, token);
                            if (art != null && art.Length > 0)
                            {
                                tag.Tag.Pictures = new TagLib.IPicture[]
                                {
                                    new TagLib.Picture
                                    {
                                        Type = TagLib.PictureType.FrontCover,
                                        MimeType = "image/jpeg",
                                        Description = "Cover",
                                        Data = new TagLib.ByteVector(art)
                                    }
                                };
                            }
                            tag.Save();
                        }
                        catch { }
                    }
                }
                catch
                {
                    try { File.Delete(finalPath); } catch { }
                    throw new Exception("The downloaded file could not be verified as playable audio");
                }

                if (duration <= 0)
                {
                    try { File.Delete(finalPath); } catch { }
                    throw new Exception("The downloaded file has no readable audio stream");
                }

                var track = new Track
                {
                    Title = job.Title,
                    Artist = job.Artist,
                    Album = hit.Album,
                    Artwork = job.Artwork,
                    Path = finalPath,
                    DurationMs = duration,
                    Preview = hit.IsPreview,
                    Source = hit.IsPreview ? "preview" : "download"
                };

                Ui(() =>
                {
                    LibraryStore.AddTrack(track);
                    job.TrackId = track.Id;
                    job.Progress = 100;
                    job.Status = "done";
                    job.Message = SizeText(new FileInfo(finalPath).Length) +
                                   "  ·  " + TimeSpan.FromMilliseconds(duration).ToString(@"m\:ss") +
                                   (hit.IsPreview ? " preview" : "");
                });
                LibraryStore.Notify(hit.IsPreview
                    ? "Saved the 30-second preview of \"" + job.Title + "\"."
                    : "Saved \"" + job.Title + "\".");
            }
            catch (OperationCanceledException)
            {
                if (tempPath != null) { try { File.Delete(tempPath); } catch { } }
                Ui(() =>
                {
                    job.Status = "cancelled";
                    job.Message = "Cancelled";
                });
                LibraryStore.Notify("Download cancelled.");
            }
            catch (Exception ex)
            {
                if (tempPath != null) { try { File.Delete(tempPath); } catch { } }
                Ui(() =>
                {
                    job.Status = "failed";
                    job.Message = ex.Message;
                });
                LibraryStore.Notify("Download failed: " + ex.Message);
            }
        }

        private static async Task<byte[]> FetchArtworkBytesAsync(string url, CancellationToken token)
        {
            if (string.IsNullOrWhiteSpace(url) || !url.StartsWith("http", StringComparison.OrdinalIgnoreCase))
                return null;
            try
            {
                using var cts = CancellationTokenSource.CreateLinkedTokenSource(token);
                cts.CancelAfter(TimeSpan.FromSeconds(6));
                var bytes = await Http.GetByteArrayAsync(url, cts.Token);
                return bytes.Length > 0 && bytes.Length < 8 * 1024 * 1024 ? bytes : null;
            }
            catch { return null; }
        }

        /// <summary>
        /// Security software sometimes holds freshly written files briefly.
        /// Retry the rename, then fall back to a copy.
        /// </summary>
        private static void MoveIntoPlace(string tempPath, string finalPath)
        {
            for (int attempt = 0; attempt < 8; attempt++)
            {
                try
                {
                    File.Move(tempPath, finalPath, true);
                    return;
                }
                catch (UnauthorizedAccessException)
                {
                    Thread.Sleep(250);
                }
                catch (IOException)
                {
                    Thread.Sleep(250);
                }
            }

            File.Copy(tempPath, finalPath, true);
            File.Delete(tempPath);
        }

        private static string UniquePath(string path)
        {
            if (!File.Exists(path)) return path;
            var dir = Path.GetDirectoryName(path);
            var name = Path.GetFileNameWithoutExtension(path);
            var ext = Path.GetExtension(path);
            for (int i = 2; i < 1000; i++)
            {
                var candidate = Path.Combine(dir, $"{name} ({i}){ext}");
                if (!File.Exists(candidate)) return candidate;
            }
            return path;
        }

        private static void Ui(Action action)
        {
            var app = Application.Current;
            if (app == null) { action(); return; }
            if (app.Dispatcher.CheckAccess()) action();
            else app.Dispatcher.Invoke(action);
        }

        public static void ClearFinished()
        {
            foreach (var job in Jobs.Where(j => j.IsDone || j.IsCancelled).ToList()) Jobs.Remove(job);
        }
    }
}
