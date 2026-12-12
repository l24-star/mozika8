using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

namespace Mozika8
{
    public class Hit
    {
        public string Id { get; set; } = "";
        public string Title { get; set; } = "";
        public string Artist { get; set; } = "";
        public string Album { get; set; } = "";
        public string Artwork { get; set; } = "";
        /// <summary>URL that can actually be streamed / downloaded by MOZIKA 8.</summary>
        public string PreviewUrl { get; set; } = "";
        public string Source { get; set; } = "deezer";
        /// <summary>Length of the audio MOZIKA 8 can really play (previews are 30 s).</summary>
        public long DurationMs { get; set; }
        /// <summary>Length advertised by the source for the full song. Never used as play time.</summary>
        public long FullDurationMs { get; set; }
        public bool Direct { get; set; }
        public string PageUrl { get; set; } = "";
        public string PageNotice { get; set; } = "";

        public bool IsPreview => (Source == "deezer" || Source == "apple") && CanPlay;
        public bool CanPlay => !string.IsNullOrWhiteSpace(PreviewUrl);
        public bool CanSave => CanPlay || Direct;

        public string BadgeText => IsPreview ? "PREVIEW" : Direct ? "AUDIO" : "PAGE";

        public string TimeText
        {
            get
            {
                if (DurationMs <= 0) return "";
                var t = TimeSpan.FromMilliseconds(DurationMs);
                return $"{(int)t.TotalMinutes}:{t.Seconds:00}";
            }
        }

        public string FullText
        {
            get
            {
                if (FullDurationMs <= 0) return "";
                var t = TimeSpan.FromMilliseconds(FullDurationMs);
                return $"{(int)t.TotalMinutes}:{t.Seconds:00}";
            }
        }

        public string Subtitle => string.Join(" · ", new[]
        {
            Artist,
            Album,
            TimeText,
            IsPreview ? "official 30-second preview" : (Direct ? "audio file" : "")
        }.Where(s => !string.IsNullOrWhiteSpace(s)));

        public string KindText => Source switch
        {
            "deezer" => "Deezer · official 30-second preview",
            "apple" => "Apple Music · official 30-second preview",
            "youtube" => "YouTube · video page",
            "spotify" => "Spotify · track page",
            "soundcloud" => "SoundCloud · track page",
            "archive" => "archive.org · free download · Creative Commons",
            "web" => "Web page",
            "link" => "Direct audio link",
            _ => Source
        };

        public string Notice => !string.IsNullOrWhiteSpace(PageNotice) ? PageNotice : Source switch
        {
            "youtube" => "YouTube does not offer an authorized full-track audio file. Open the official video, or paste a direct audio link to save full-length audio.",
            "spotify" => "Spotify streams are protected and cannot be downloaded by MOZIKA 8. Open the track in Spotify, or paste a direct audio link.",
            "soundcloud" => "SoundCloud only allows playback on its own player for most tracks. Open the official page, or paste a direct audio link.",
            "web" => "This page does not expose an authorized audio file. Open the official page, or paste a direct audio link.",
            _ => ""
        };

        public string Tooltip => IsPreview && FullText.Length > 0
            ? $"Plays and saves the official {TimeText} preview. Full track is {FullText} — full-length download is not available."
            : Title;
    }

    public class ResolveResult
    {
        public Hit Hit { get; set; }
        public string Error { get; set; } = "";
        public bool HasNotice => Hit != null && !string.IsNullOrWhiteSpace(Hit.Notice);
    }

    public static class Catalog
    {
        private static readonly HttpClient Http = CreateClient();

        private static HttpClient CreateClient()
        {
            var c = new HttpClient { Timeout = TimeSpan.FromSeconds(20) };
            c.DefaultRequestHeaders.UserAgent.ParseAdd("Mozilla/5.0 (Windows NT 10.0; Win64; x64) MOZIKA8/1.1");
            c.DefaultRequestHeaders.Accept.ParseAdd("application/json");
            return c;
        }

        private static string Str(JsonElement el, string name)
            => el.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : "";

        private static long Num(JsonElement el, string name)
        {
            if (!el.TryGetProperty(name, out var v)) return 0;
            if (v.ValueKind == JsonValueKind.Number && v.TryGetInt64(out var l)) return l;
            if (v.ValueKind == JsonValueKind.String && long.TryParse(v.GetString(), out var p)) return p;
            return 0;
        }

        public static async Task<List<Hit>> SearchAsync(string term)
        {
            var results = new List<Hit>();
            if (string.IsNullOrWhiteSpace(term)) return results;

            try
            {
                var url = "https://api.deezer.com/search?q=" + Uri.EscapeDataString(term.Trim()) + "&limit=30";
                var json = await Http.GetStringAsync(url);
                using var doc = JsonDocument.Parse(json);
                if (doc.RootElement.TryGetProperty("data", out var data) && data.ValueKind == JsonValueKind.Array)
                {
                    foreach (var item in data.EnumerateArray())
                    {
                        var album = item.TryGetProperty("album", out var a) ? a : default;
                        var artist = item.TryGetProperty("artist", out var ar) ? ar : default;
                        var art = album.ValueKind == JsonValueKind.Object ? Str(album, "cover_xl") : "";
                        if (string.IsNullOrWhiteSpace(art) && album.ValueKind == JsonValueKind.Object)
                            art = Str(album, "cover_big");
                        var preview = Str(item, "preview");
                        var trackId = Str(item, "id");
                        results.Add(new Hit
                        {
                            Id = trackId,
                            Title = Str(item, "title"),
                            Artist = artist.ValueKind == JsonValueKind.Object ? Str(artist, "name") : "",
                            Album = album.ValueKind == JsonValueKind.Object ? Str(album, "title") : "",
                            Artwork = art,
                            FullDurationMs = Num(item, "duration") * 1000,
                            PreviewUrl = preview,
                            DurationMs = string.IsNullOrWhiteSpace(preview) ? 0 : 30000,
                            Source = "deezer",
                            PageUrl = string.IsNullOrWhiteSpace(trackId) ? "" : "https://www.deezer.com/track/" + trackId
                        });
                    }
                }
            }
            catch { }

            if (results.Count == 0)
            {
                try
                {
                    var url = "https://itunes.apple.com/search?term=" + Uri.EscapeDataString(term.Trim()) +
                              "&media=music&entity=song&limit=30";
                    var json = await Http.GetStringAsync(url);
                    using var doc = JsonDocument.Parse(json);
                    if (doc.RootElement.TryGetProperty("results", out var arr) && arr.ValueKind == JsonValueKind.Array)
                    {
                        foreach (var item in arr.EnumerateArray())
                        {
                            var preview = Str(item, "previewUrl");
                            var trackId = Str(item, "trackId");
                            results.Add(new Hit
                            {
                                Id = trackId,
                                Title = Str(item, "trackName"),
                                Artist = Str(item, "artistName"),
                                Album = Str(item, "collectionName"),
                                Artwork = Str(item, "artworkUrl100").Replace("100x100", "600x600"),
                                FullDurationMs = Num(item, "trackTimeMillis"),
                                PreviewUrl = preview,
                                DurationMs = string.IsNullOrWhiteSpace(preview) ? 0 : 30000,
                                Source = "apple",
                                PageUrl = Str(item, "trackViewUrl")
                            });
                        }
                    }
                }
                catch { }
            }

            try { results.AddRange(await ArchiveSearchAsync(term)); } catch { }

            return results;
        }

        /// <summary>
        /// Free, fully downloadable music from archive.org collections that publish
        /// Creative Commons / public-domain audio (netlabels, open-source audio, live
        /// music archive). Every file is a real, full-length download.
        /// </summary>
        private static async Task<List<Hit>> ArchiveSearchAsync(string term)
        {
            var hits = new List<Hit>();
            var q = "mediatype:(audio) AND (collection:(opensource_audio) OR collection:(netlabels) " +
                    "OR collection:(etree) OR collection:(audio_music)) AND " +
                    "(title:(" + term.Trim() + ") OR creator:(" + term.Trim() + "))";
            var url = "https://archive.org/advancedsearch.php?q=" + Uri.EscapeDataString(q) +
                      "&fl[]=identifier&fl[]=title&fl[]=creator&rows=10&page=1&output=json";
            using var doc = JsonDocument.Parse(await Http.GetStringAsync(url));
            if (!doc.RootElement.TryGetProperty("response", out var resp) ||
                !resp.TryGetProperty("docs", out var docs) || docs.ValueKind != JsonValueKind.Array)
                return hits;

            var ids = new List<(string id, string title, string creator)>();
            foreach (var d in docs.EnumerateArray())
            {
                var id = Str(d, "identifier");
                if (string.IsNullOrWhiteSpace(id)) continue;
                var creator = d.TryGetProperty("creator", out var c)
                    ? (c.ValueKind == JsonValueKind.Array ? string.Join(", ", c.EnumerateArray()
                        .Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString())) : Str(d, "creator"))
                    : "";
                ids.Add((id, Str(d, "title"), creator));
            }

            var gate = new SemaphoreSlim(4);
            var tasks = ids.Select(async entry =>
            {
                await gate.WaitAsync();
                try
                {
                    var hit = await ArchiveItemAsync(entry.id, entry.title, entry.creator);
                    if (hit != null) lock (hits) hits.Add(hit);
                }
                catch { }
                finally { gate.Release(); }
            });
            await Task.WhenAll(tasks);
            return hits;
        }

        private static long LengthMs(string text)
        {
            if (string.IsNullOrWhiteSpace(text)) return 0;
            text = text.Trim();
            if (text.Contains(':'))
            {
                var parts = text.Split(':');
                double total = 0;
                foreach (var p in parts)
                {
                    if (!double.TryParse(p, System.Globalization.NumberStyles.Float,
                            System.Globalization.CultureInfo.InvariantCulture, out var v)) return 0;
                    total = total * 60 + v;
                }
                return (long)(total * 1000);
            }
            return double.TryParse(text, System.Globalization.NumberStyles.Float,
                System.Globalization.CultureInfo.InvariantCulture, out var secs) && secs > 0
                ? (long)(secs * 1000) : 0;
        }

        private static async Task<Hit> ArchiveItemAsync(string identifier, string title, string creator)
        {
            var json = await Http.GetStringAsync("https://archive.org/metadata/" + Uri.EscapeDataString(identifier));
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (!root.TryGetProperty("files", out var files) || files.ValueKind != JsonValueKind.Array)
                return null;

            JsonElement? chosen = null;
            foreach (var f in files.EnumerateArray())
            {
                var name = Str(f, "name");
                var format = Str(f, "format");
                if (string.IsNullOrWhiteSpace(name)) continue;
                var lower = name.ToLowerInvariant();
                if (!(lower.EndsWith(".mp3") || lower.EndsWith(".ogg") || lower.EndsWith(".flac"))) continue;
                if (lower.Contains("_spectrogram") || lower.Contains("_sample")) continue;
                if (format.Contains("Spectrogram") || format.Contains("Item Tile")) continue;
                chosen = f;
                if (format.Contains("VBR MP3") || format == "MP3") break;
            }
            if (chosen == null) return null;

            var file = chosen.Value;
            var name2 = Str(file, "name");
            var durationMs = LengthMs(Str(file, "length"));
            if (durationMs <= 0) return null;

            var encoded = string.Join("/", name2.Split('/').Select(Uri.EscapeDataString));
            return new Hit
            {
                Id = "archive:" + identifier,
                Title = string.IsNullOrWhiteSpace(title) ? identifier : title,
                Artist = creator,
                Album = "archive.org",
                Artwork = "https://archive.org/services/img/" + Uri.EscapeDataString(identifier),
                PreviewUrl = "https://archive.org/download/" + Uri.EscapeDataString(identifier) + "/" + encoded,
                DurationMs = durationMs,
                Direct = true,
                Source = "archive",
                PageUrl = "https://archive.org/details/" + Uri.EscapeDataString(identifier)
            };
        }

        public static async Task<Hit> LookupDeezerAsync(string id)
        {
            try
            {
                var json = await Http.GetStringAsync("https://api.deezer.com/track/" + Uri.EscapeDataString(id));
                using var doc = JsonDocument.Parse(json);
                var root = doc.RootElement;
                if (root.TryGetProperty("error", out _)) return null;
                var album = root.TryGetProperty("album", out var a) ? a : default;
                var artist = root.TryGetProperty("artist", out var ar) ? ar : default;
                var art = album.ValueKind == JsonValueKind.Object ? Str(album, "cover_xl") : "";
                var preview = Str(root, "preview");
                return new Hit
                {
                    Id = Str(root, "id"),
                    Title = Str(root, "title"),
                    Artist = artist.ValueKind == JsonValueKind.Object ? Str(artist, "name") : "",
                    Album = album.ValueKind == JsonValueKind.Object ? Str(album, "title") : "",
                    Artwork = art,
                    FullDurationMs = Num(root, "duration") * 1000,
                    PreviewUrl = preview,
                    DurationMs = string.IsNullOrWhiteSpace(preview) ? 0 : 30000,
                    Source = "deezer",
                    PageUrl = "https://www.deezer.com/track/" + Str(root, "id")
                };
            }
            catch { return null; }
        }

        public static async Task<Hit> LookupItunesAsync(string id)
        {
            try
            {
                var json = await Http.GetStringAsync(
                    "https://itunes.apple.com/lookup?id=" + Uri.EscapeDataString(id) + "&entity=song");
                using var doc = JsonDocument.Parse(json);
                if (!doc.RootElement.TryGetProperty("results", out var arr) || arr.GetArrayLength() == 0)
                    return null;
                var item = arr[0];
                var preview = Str(item, "previewUrl");
                return new Hit
                {
                    Id = Str(item, "trackId"),
                    Title = Str(item, "trackName"),
                    Artist = Str(item, "artistName"),
                    Album = Str(item, "collectionName"),
                    Artwork = Str(item, "artworkUrl100").Replace("100x100", "600x600"),
                    FullDurationMs = Num(item, "trackTimeMillis"),
                    PreviewUrl = preview,
                    DurationMs = string.IsNullOrWhiteSpace(preview) ? 0 : 30000,
                    Source = "apple",
                    PageUrl = Str(item, "trackViewUrl")
                };
            }
            catch { return null; }
        }

        public static async Task<ResolveResult> ResolveAsync(string raw)
        {
            var url = (raw ?? "").Trim();
            if (url.Length == 0) return new ResolveResult { Error = "Paste a link first." };
            var lower = url.ToLowerInvariant();

            if (lower.Contains("youtube.com") || lower.Contains("youtu.be") || lower.Contains("music.youtube"))
            {
                var page = await OEmbedAsync(url, "youtube");
                if (page != null) return new ResolveResult { Hit = page };
                return new ResolveResult
                {
                    Error = "That YouTube link could not be read. Check the link, or paste a direct audio file URL."
                };
            }

            if (lower.Contains("open.spotify.com") || lower.Contains("spotify.link"))
            {
                var page = await OEmbedAsync(url, "spotify", "https://open.spotify.com/oembed?url=");
                if (page != null) return new ResolveResult { Hit = page };
                return new ResolveResult
                {
                    Error = "That Spotify link could not be read. Check the link, or paste a direct audio file URL."
                };
            }

            if (lower.Contains("soundcloud.com"))
            {
                var page = await OEmbedAsync(url, "soundcloud", "https://soundcloud.com/oembed?format=json&url=");
                if (page != null) return new ResolveResult { Hit = page };
                return new ResolveResult
                {
                    Error = "That SoundCloud link could not be read. Check the link, or paste a direct audio file URL."
                };
            }

            var dz = Regex.Match(lower, @"deezer\.com/(?:[a-z]{2}/)?track/(\d+)");
            if (dz.Success)
            {
                var hit = await LookupDeezerAsync(dz.Groups[1].Value);
                return hit != null ? new ResolveResult { Hit = hit }
                    : new ResolveResult { Error = "That Deezer track could not be loaded." };
            }
            if (lower.Contains("deezer.com"))
                return new ResolveResult
                {
                    Error = "Open a single Deezer track link (deezer.com/track/…). Albums and playlists are not expanded."
                };

            if (lower.Contains("music.apple.com") || lower.Contains("itunes.apple.com"))
            {
                var m = Regex.Match(url, @"[?&]i=(\d+)");
                if (!m.Success) m = Regex.Match(url, @"/(\d{6,})");
                if (m.Success)
                {
                    var hit = await LookupItunesAsync(m.Groups[1].Value);
                    if (hit != null) return new ResolveResult { Hit = hit };
                }
                return new ResolveResult
                {
                    Error = "That Apple Music link is not a single song. Open the song, then copy its link."
                };
            }

            var exts = new[] { ".mp3", ".m4a", ".aac", ".wav", ".ogg", ".oga", ".flac", ".opus" };
            var pathLower = lower.Split('?')[0];
            bool looksAudio = exts.Any(pathLower.EndsWith);
            if (looksAudio || lower.StartsWith("http"))
            {
                var probe = await ProbeAsync(url);
                bool audio = looksAudio || (probe.contentType ?? "").StartsWith("audio", StringComparison.OrdinalIgnoreCase);
                if (audio)
                {
                    var file = url.Split('/').Last().Split('?')[0];
                    var name = file.Contains('.') ? file[..file.LastIndexOf('.')] : file;
                    name = Uri.UnescapeDataString(name).Replace('_', ' ').Replace('-', ' ').Trim();
                    return new ResolveResult
                    {
                        Hit = new Hit
                        {
                            Id = "link",
                            Title = string.IsNullOrWhiteSpace(name) ? "Direct audio" : char.ToUpper(name[0]) + name[1..],
                            Artist = "Direct link",
                            PreviewUrl = url,
                            PageUrl = url,
                            Artwork = "",
                            Source = "link",
                            Direct = true,
                            PageNotice = "Direct audio file. It is downloaded and saved exactly as the server provides it."
                        }
                    };
                }

                if (!lower.StartsWith("http"))
                    return new ResolveResult { Error = "That link is not a direct audio file." };

                var host = Uri.TryCreate(url, UriKind.Absolute, out var u) ? u.Host : "web page";
                return new ResolveResult
                {
                    Hit = new Hit
                    {
                        Id = "web:" + url,
                        Title = host,
                        Artist = "Web page",
                        Source = "web",
                        PageUrl = url,
                        PageNotice = "This page does not expose an authorized audio file. " +
                                      "Open the official page, or paste a direct audio link (MP3, M4A, OGG, FLAC…)."
                    }
                };
            }

            return new ResolveResult
            {
                Error = "Unsupported link. Use a direct audio URL, or a Deezer / Apple Music / YouTube / Spotify link."
            };
        }

        private static async Task<Hit> OEmbedAsync(string pageUrl, string source, string endpoint = null)
        {
            try
            {
                var api = endpoint ?? "https://www.youtube.com/oembed?format=json&url=";
                var json = await Http.GetStringAsync(api + Uri.EscapeDataString(pageUrl));
                using var doc = JsonDocument.Parse(json);
                var root = doc.RootElement;
                var title = Str(root, "title");
                if (string.IsNullOrWhiteSpace(title)) title = Str(root, "html");
                var author = Str(root, "author_name");
                var thumb = Str(root, "thumbnail_url");
                if (string.IsNullOrWhiteSpace(title) && string.IsNullOrWhiteSpace(thumb)) return null;
                return new Hit
                {
                    Id = source + ":" + pageUrl,
                    Title = title,
                    Artist = author,
                    Artwork = thumb,
                    Source = source,
                    PageUrl = pageUrl,
                    DurationMs = 0,
                    PreviewUrl = ""
                };
            }
            catch { return null; }
        }

        private static async Task<(string contentType, long length)> ProbeAsync(string url)
        {
            try
            {
                using var req = new HttpRequestMessage(HttpMethod.Head, url);
                using var res = await Http.SendAsync(req, HttpCompletionOption.ResponseHeadersRead);
                if (res.IsSuccessStatusCode)
                    return (res.Content.Headers.ContentType?.MediaType ?? "", res.Content.Headers.ContentLength ?? 0);
            }
            catch { }
            try
            {
                using var req = new HttpRequestMessage(HttpMethod.Get, url);
                req.Headers.Range = new System.Net.Http.Headers.RangeHeaderValue(0, 0);
                using var res = await Http.SendAsync(req, HttpCompletionOption.ResponseHeadersRead);
                if (res.IsSuccessStatusCode)
                    return (res.Content.Headers.ContentType?.MediaType ?? "", res.Content.Headers.ContentLength ?? 0);
            }
            catch { }
            return ("", 0);
        }
    }
}
