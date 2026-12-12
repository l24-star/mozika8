using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

namespace Mozika8
{
    public static class CloudSync
    {
        private static readonly HttpClient Http = new HttpClient { Timeout = TimeSpan.FromSeconds(25) };
        private static string _access;
        private static string _refresh;
        private static long _expires;
        private static Timer _dirtyTimer;

        public static string Email { get; private set; } = "";
        public static string UserId { get; private set; } = "";
        public static bool SignedIn => !string.IsNullOrWhiteSpace(_access);

        public static event Action Changed;

        private static string SessionFile =>
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
                "MOZIKA 8", "session.json");

        public static void Init()
        {
            try
            {
                if (!File.Exists(SessionFile)) return;
                using var doc = JsonDocument.Parse(File.ReadAllText(SessionFile));
                var r = doc.RootElement;
                _access = r.TryGetProperty("access", out var a) ? a.GetString() : null;
                _refresh = r.TryGetProperty("refresh", out var rf) ? rf.GetString() : null;
                _expires = r.TryGetProperty("expires", out var e) && e.TryGetInt64(out var l) ? l : 0;
                Email = r.TryGetProperty("email", out var em) ? em.GetString() : "";
                UserId = r.TryGetProperty("uid", out var ui) ? ui.GetString() : "";
            }
            catch { }
        }

        private static void SaveSession()
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(SessionFile) ?? ".");
                var json = JsonSerializer.Serialize(new
                {
                    access = _access,
                    refresh = _refresh,
                    expires = _expires,
                    email = Email,
                    uid = UserId
                });
                File.WriteAllText(SessionFile, json);
            }
            catch { }
            Changed?.Invoke();
        }

        public static void SignOut()
        {
            _access = null;
            _refresh = null;
            _expires = 0;
            Email = "";
            UserId = "";
            try { File.Delete(SessionFile); } catch { }
            Changed?.Invoke();
        }

        public static void MarkDirty()
        {
            if (!Config.Configured || !SignedIn) return;
            _dirtyTimer?.Dispose();
            _dirtyTimer = new Timer(_ => { _ = SyncNowAsync(); }, null, 4000, Timeout.Infinite);
        }

        /* -------------------- Google sign-in (loopback) -------------------- */

        public static async Task<bool> SignInAsync()
        {
            if (!Config.Configured)
            {
                LibraryStore.Notify("Google sign-in needs a Supabase project. Set SupabaseUrl and " +
                                    "SupabaseAnonKey in Config.cs, then rebuild. The app works fully offline.");
                return false;
            }

            TcpListener server = null;
            int port = 0;
            for (int p = 53682; p < 53692; p++)
            {
                try
                {
                    server = new TcpListener(IPAddress.Loopback, p);
                    server.Start();
                    port = p;
                    break;
                }
                catch { server = null; }
            }
            if (server == null)
            {
                LibraryStore.Notify("Could not open a local port for Google sign-in.");
                return false;
            }

            var redirect = $"http://127.0.0.1:{port}/callback";
            var authorize = $"{Config.SupabaseUrl}/auth/v1/authorize?provider=google" +
                            $"&redirect_to={Uri.EscapeDataString(redirect)}";

            try
            {
                Process.Start(new ProcessStartInfo(authorize) { UseShellExecute = true });
            }
            catch
            {
                LibraryStore.Notify("Could not open your browser for Google sign-in.");
                server.Stop();
                return false;
            }

            var deadline = DateTime.UtcNow.AddMinutes(4);
            bool ok = false;
            try
            {
                while (DateTime.UtcNow < deadline)
                {
                    using var client = await server.AcceptTcpClientAsync();
                    using var stream = client.GetStream();
                    var request = await ReadRequestAsync(stream);
                    if (request.method == "POST" && request.path.StartsWith("/token"))
                    {
                        await WriteHtmlAsync(stream, SuccessPage());
                        ParseTokens(request.body);
                        ok = true;
                        break;
                    }
                    await WriteHtmlAsync(stream, LoginPage());
                }
            }
            catch { }
            finally { server.Stop(); }

            if (!ok)
            {
                LibraryStore.Notify("Google sign-in was cancelled.");
                return false;
            }

            await LoadUserAsync();
            if (!SignedIn)
            {
                LibraryStore.Notify("Sign-in did not complete.");
                return false;
            }

            await SyncNowAsync();
            LibraryStore.Notify("Signed in as " + Email);
            return true;
        }

        private static async Task<(string method, string path, string body)> ReadRequestAsync(NetworkStream stream)
        {
            var head = new StringBuilder();
            var one = new byte[1];
            while (!head.ToString().EndsWith("\r\n\r\n") && head.Length < 16384)
            {
                int n = await stream.ReadAsync(one, 0, 1);
                if (n == 0) break;
                head.Append((char)one[0]);
            }

            var lines = head.ToString().Split("\r\n");
            var first = lines.Length > 0 ? lines[0].Split(' ') : Array.Empty<string>();
            var method = first.Length > 0 ? first[0] : "GET";
            var path = first.Length > 1 ? first[1] : "/";

            int contentLength = 0;
            foreach (var line in lines)
            {
                if (line.StartsWith("Content-Length:", StringComparison.OrdinalIgnoreCase))
                {
                    int.TryParse(line.Substring(15).Trim(), out contentLength);
                }
            }

            var body = "";
            if (contentLength > 0)
            {
                var buffer = new byte[contentLength];
                int read = 0;
                while (read < contentLength)
                {
                    int n = await stream.ReadAsync(buffer, read, contentLength - read);
                    if (n == 0) break;
                    read += n;
                }
                body = Encoding.UTF8.GetString(buffer, 0, read);
            }

            return (method.ToUpperInvariant(), path, body);
        }

        private static async Task WriteHtmlAsync(NetworkStream stream, string html)
        {
            var body = Encoding.UTF8.GetBytes(html);
            var headers = $"HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {body.Length}\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n";
            await stream.WriteAsync(Encoding.ASCII.GetBytes(headers));
            await stream.WriteAsync(body);
            await stream.FlushAsync();
        }

        private static string LoginPage() => @"<!doctype html>
<meta charset='utf-8'><title>MOZIKA 8</title>
<body style='margin:0;background:#0b0b0f;color:#f4f4f7;font-family:Segoe UI,system-ui;display:flex;align-items:center;justify-content:center;height:100vh'>
<div style='text-align:center;max-width:360px;padding:24px'>
  <div style='width:56px;height:56px;background:#e50914;border-radius:15px;margin:0 auto 20px;display:flex;align-items:center;justify-content:center'>
    <div style='display:flex;gap:4px;align-items:center'>
      <span style='width:4px;height:14px;background:#fff;border-radius:2px'></span>
      <span style='width:4px;height:26px;background:#fff;border-radius:2px'></span>
      <span style='width:4px;height:19px;background:#fff;border-radius:2px'></span>
      <span style='width:4px;height:10px;background:#fff;border-radius:2px'></span>
    </div>
  </div>
  <h2 style='margin:0;font-size:19px' id='t'>Signing you in…</h2>
  <p style='color:#9a9aab;font-size:13px' id='s'>Finishing the secure Google handshake.</p>
</div>
<script>
fetch('/token', { method: 'POST', headers: { 'Content-Type': 'text/plain' }, body: location.hash.slice(1) })
  .then(function () { document.getElementById('t').textContent = 'Signed in'; document.getElementById('s').textContent = 'You can close this tab and return to MOZIKA 8.'; })
  .catch(function () { document.getElementById('t').textContent = 'Sign-in failed'; document.getElementById('s').textContent = 'Return to MOZIKA 8 and try again.'; });
</script>";

        private static string SuccessPage() => @"<!doctype html>
<meta charset='utf-8'><title>MOZIKA 8</title>
<body style='margin:0;background:#0b0b0f;color:#f4f4f7;font-family:Segoe UI,system-ui;display:flex;align-items:center;justify-content:center;height:100vh'>
<div style='text-align:center'><h2 style='margin:0 0 6px'>Signed in</h2>
<p style='color:#9a9aab;font-size:13px'>You can close this tab and return to MOZIKA 8.</p></div>";

        private static void ParseTokens(string body)
        {
            var map = new Dictionary<string, string>();
            foreach (var part in (body ?? "").Split('&', StringSplitOptions.RemoveEmptyEntries))
            {
                var i = part.IndexOf('=');
                if (i < 0) continue;
                map[part[..i]] = Uri.UnescapeDataString(part[(i + 1)..]);
            }
            if (!map.TryGetValue("access_token", out var access) || string.IsNullOrWhiteSpace(access)) return;
            _access = access;
            _refresh = map.TryGetValue("refresh_token", out var rt) ? rt : null;
            _expires = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() +
                       (map.TryGetValue("expires_in", out var ex) && long.TryParse(ex, out var secs) ? secs : 3600) * 1000;
            SaveSession();
        }

        private static async Task<bool> RefreshAsync()
        {
            if (string.IsNullOrWhiteSpace(_access)) return false;
            if (DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() < _expires - 60000) return true;
            if (string.IsNullOrWhiteSpace(_refresh)) return false;

            try
            {
                var json = JsonSerializer.Serialize(new { refresh_token = _refresh });
                using var req = new HttpRequestMessage(HttpMethod.Post,
                    $"{Config.SupabaseUrl}/auth/v1/token?grant_type=refresh_token");
                req.Headers.Add("apikey", Config.SupabaseAnonKey);
                req.Content = new StringContent(json, Encoding.UTF8, "application/json");
                using var res = await Http.SendAsync(req);
                if (!res.IsSuccessStatusCode) return false;
                using var doc = JsonDocument.Parse(await res.Content.ReadAsStringAsync());
                var r = doc.RootElement;
                _access = r.TryGetProperty("access_token", out var a) ? a.GetString() : _access;
                if (r.TryGetProperty("refresh_token", out var rf) && !string.IsNullOrWhiteSpace(rf.GetString()))
                    _refresh = rf.GetString();
                _expires = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() +
                           (r.TryGetProperty("expires_in", out var e) && e.TryGetInt64(out var l) ? l : 3600) * 1000;
                SaveSession();
                return true;
            }
            catch { return false; }
        }

        private static async Task LoadUserAsync()
        {
            if (!await RefreshAsync()) return;
            try
            {
                using var req = new HttpRequestMessage(HttpMethod.Get, $"{Config.SupabaseUrl}/auth/v1/user");
                req.Headers.Add("apikey", Config.SupabaseAnonKey);
                req.Headers.Add("Authorization", "Bearer " + _access);
                using var res = await Http.SendAsync(req);
                if (!res.IsSuccessStatusCode) return;
                using var doc = JsonDocument.Parse(await res.Content.ReadAsStringAsync());
                var r = doc.RootElement;
                if (r.TryGetProperty("id", out var id)) UserId = id.GetString();
                if (r.TryGetProperty("email", out var em)) Email = em.GetString();
                SaveSession();
            }
            catch { }
        }

        /* -------------------- sync -------------------- */

        public static async Task SyncNowAsync()
        {
            if (!Config.Configured || !SignedIn) return;
            if (!await RefreshAsync()) return;

            try
            {
                // pull
                using (var req = new HttpRequestMessage(HttpMethod.Get,
                    $"{Config.SupabaseUrl}/rest/v1/mozika8_state?select=data&user_id=eq.{UserId}"))
                {
                    req.Headers.Add("apikey", Config.SupabaseAnonKey);
                    req.Headers.Add("Authorization", "Bearer " + _access);
                    using var res = await Http.SendAsync(req);
                    if (res.IsSuccessStatusCode)
                    {
                        var text = await res.Content.ReadAsStringAsync();
                        MergeRemote(text);
                    }
                }

                // push
                var payload = new JsonObject
                {
                    ["user_id"] = UserId,
                    ["data"] = BuildPayload(),
                    ["updated_at"] = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
                };
                using (var req = new HttpRequestMessage(HttpMethod.Post,
                    $"{Config.SupabaseUrl}/rest/v1/mozika8_state?on_conflict=user_id"))
                {
                    req.Headers.Add("apikey", Config.SupabaseAnonKey);
                    req.Headers.Add("Authorization", "Bearer " + _access);
                    req.Headers.Add("Prefer", "resolution=merge-duplicates,return=minimal");
                    req.Content = new StringContent(payload.ToJsonString(), Encoding.UTF8, "application/json");
                    using var res = await Http.SendAsync(req);
                }

                LibraryStore.Prefs.LastSync = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                LibraryStore.Save();
                LibraryStore.Raise();
                LibraryStore.Notify("Synced just now.");
            }
            catch
            {
                LibraryStore.Notify("Cloud sync failed. Check your connection.");
            }
        }

        private static JsonObject BuildPayload()
        {
            var playlists = new JsonArray();
            foreach (var p in LibraryStore.Playlists)
            {
                playlists.Add(new JsonObject
                {
                    ["id"] = p.Id,
                    ["name"] = p.Name,
                    ["trackIds"] = new JsonArray(p.TrackIds.Select(id => JsonValue.Create(id) as JsonNode).ToArray()),
                    ["createdAt"] = p.CreatedAt
                });
            }
            var favorites = new JsonArray(LibraryStore.Favorites
                .Select(f => JsonValue.Create(f) as JsonNode).ToArray());
            var history = new JsonArray(LibraryStore.History
                .Select(f => JsonValue.Create(f) as JsonNode).ToArray());

            return new JsonObject
            {
                ["app"] = "MOZIKA 8",
                ["version"] = 1,
                ["favorites"] = favorites,
                ["history"] = history,
                ["playlists"] = playlists,
                ["prefs"] = new JsonObject { ["theme"] = LibraryStore.Prefs.Theme }
            };
        }

        private static void MergeRemote(string json)
        {
            try
            {
                using var doc = JsonDocument.Parse(json);
                if (doc.RootElement.ValueKind != JsonValueKind.Array ||
                    doc.RootElement.GetArrayLength() == 0) return;
                var row = doc.RootElement[0];
                if (!row.TryGetProperty("data", out var data) || data.ValueKind != JsonValueKind.Object) return;

                if (data.TryGetProperty("favorites", out var favs) && favs.ValueKind == JsonValueKind.Array)
                {
                    foreach (var f in favs.EnumerateArray())
                    {
                        var id = f.GetString();
                        if (!string.IsNullOrWhiteSpace(id)) LibraryStore.Favorites.Add(id);
                    }
                }

                if (data.TryGetProperty("playlists", out var pls) && pls.ValueKind == JsonValueKind.Array)
                {
                    foreach (var p in pls.EnumerateArray())
                    {
                        var id = p.TryGetProperty("id", out var pid) ? pid.GetString() : null;
                        if (string.IsNullOrWhiteSpace(id)) continue;
                        if (LibraryStore.Playlists.Any(x => x.Id == id)) continue;
                        var playlist = new Playlist
                        {
                            Id = id,
                            Name = p.TryGetProperty("name", out var n) ? n.GetString() ?? "Playlist" : "Playlist",
                            CreatedAt = p.TryGetProperty("createdAt", out var c) && c.TryGetInt64(out var ct)
                                ? ct : DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
                        };
                        if (p.TryGetProperty("trackIds", out var ids) && ids.ValueKind == JsonValueKind.Array)
                        {
                            foreach (var t in ids.EnumerateArray())
                            {
                                var tid = t.GetString();
                                if (!string.IsNullOrWhiteSpace(tid)) playlist.TrackIds.Add(tid);
                            }
                        }
                        LibraryStore.Playlists.Add(playlist);
                    }
                }

                LibraryStore.Save();
                LibraryStore.Raise();
            }
            catch { }
        }
    }
}
