using System;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using Microsoft.Win32;

namespace Mozika8
{
    public partial class App : Application
    {
        protected override void OnStartup(StartupEventArgs e)
        {
            base.OnStartup(e);

            if (System.Linq.Enumerable.Contains(e.Args, "--selftest"))
            {
                ShutdownMode = ShutdownMode.OnExplicitShutdown;
                RunSelfTest();
                return;
            }

            if (System.Linq.Enumerable.Contains(e.Args, "--seed"))
            {
                ShutdownMode = ShutdownMode.OnExplicitShutdown;
                RunSeed();
                return;
            }

            if (System.Linq.Enumerable.Contains(e.Args, "--shots"))
            {
                ShutdownMode = ShutdownMode.OnExplicitShutdown;
                RunShots();
                return;
            }

            DispatcherUnhandledException += (_, args) =>
            {
                LibraryStore.Notify("Something went wrong: " + args.Exception.Message);
                args.Handled = true;
            };

            LibraryStore.Init();
            CloudSync.Init();

            var theme = LibraryStore.Prefs.Theme;
            if (theme == "system") theme = IsSystemDark() ? "dark" : "light";
            Theme.Apply(theme);

            var window = new MainWindow();
            MainWindow = window;
            window.Show();
        }

        private static bool IsSystemDark()
        {
            try
            {
                using var key = Registry.CurrentUser.OpenSubKey(
                    @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
                var value = key?.GetValue("AppsUseLightTheme");
                if (value is int i) return i == 0;
            }
            catch { }
            return true;
        }

        /* -------------------- headless smoke test -------------------- */

        private async void RunSelfTest()
        {
            var log = new System.Text.StringBuilder();
            var file = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "mozika8-selftest.txt");
            try
            {
                LibraryStore.Init();
                CloudSync.Init();

                var hits = await Catalog.SearchAsync("daft punk");
                log.AppendLine("search hits: " + hits.Count);

                try
                {
                    var probe = System.IO.Path.Combine(Downloader.MusicFolder, "mozika8-probe.bin");
                    System.IO.File.WriteAllText(probe, "probe");
                    System.IO.File.Move(probe, probe + ".moved", true);
                    System.IO.File.Delete(probe + ".moved");
                    log.AppendLine("move probe: ok in " + Downloader.MusicFolder);
                }
                catch (Exception pex)
                {
                    log.AppendLine("move probe failed: " + pex);
                }

                var hit = hits.FirstOrDefault(h => !string.IsNullOrWhiteSpace(h.PreviewUrl) &&
                    !LibraryStore.Tracks.Any(t =>
                        string.Equals(t.Title?.Trim(), h.Title?.Trim(), StringComparison.OrdinalIgnoreCase) &&
                        string.Equals(t.Artist?.Trim(), h.Artist?.Trim(), StringComparison.OrdinalIgnoreCase)))
                    ?? hits.FirstOrDefault(h => !string.IsNullOrWhiteSpace(h.PreviewUrl));
                log.AppendLine("first hit: " + hit?.Title + " | " + hit?.Artist + " | " + hit?.PreviewUrl);

                if (hit != null)
                {
                    var resolved = await Catalog.ResolveAsync(hit.PreviewUrl);
                    log.AppendLine("resolve preview URL -> direct: " + (resolved.Hit != null) + " | err: " + resolved.Error);

                    var blocked = await Catalog.ResolveAsync("https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT");
                    log.AppendLine("spotify handled: " + (blocked.Hit != null) +
                                   " | playable=" + (blocked.Hit?.CanPlay ?? false) +
                                   " | notice=" + blocked.Hit?.Notice);

                    var yt = await Catalog.ResolveAsync("https://www.youtube.com/watch?v=dQw4w9WgXcQ");
                    log.AppendLine("youtube handled: " + (yt.Hit != null) +
                                   " | title=" + yt.Hit?.Title +
                                   " | playable=" + (yt.Hit?.CanPlay ?? false));

                    var dzPage = await Catalog.ResolveAsync("https://www.deezer.com/track/3135556");
                    log.AppendLine("deezer page: " + (dzPage.Hit != null) +
                                   " | play=" + (dzPage.Hit?.TimeText) +
                                   " | full=" + (dzPage.Hit?.FullText) +
                                   " | preview=" + (dzPage.Hit?.IsPreview ?? false));

                    log.AppendLine("dialog host self-check: " + Dialogs.Verify());

                    var probePlaylist = LibraryStore.CreatePlaylist("selftest playlist");
                    bool added = LibraryStore.AddToPlaylist(probePlaylist.Id, "no-such-track");
                    log.AppendLine("playlist create: ok | invalid track rejected: " + (!added));
                    LibraryStore.DeletePlaylist(probePlaylist.Id);

                    int before = LibraryStore.Tracks.Count;
                    await Downloader.EnqueueAsync(hit);

                    DownloadJob job = null;
                    for (int i = 0; i < 180; i++)
                    {
                        job = Downloader.Jobs.FirstOrDefault();
                        if (job != null && (job.IsDone || job.IsFailed)) break;
                        await Task.Delay(500);
                    }

                    log.AppendLine("download status: " + job?.Status + " | " + job?.Message);
                    log.AppendLine("download file exists: " + (!string.IsNullOrWhiteSpace(job?.TrackId) && LibraryStore.ById(job.TrackId) != null));
                    log.AppendLine("library before/after: " + before + " -> " + LibraryStore.Tracks.Count);

                    var track = LibraryStore.ById(job?.TrackId ?? "")
                                ?? LibraryStore.Tracks.FirstOrDefault(t => t.Preview);
                    if (track != null)
                    {
                        log.AppendLine("track path: " + track.Path);
                        log.AppendLine("track duration ms: " + track.DurationMs);
                        log.AppendLine("track preview flag: " + track.Preview);
                        log.AppendLine("track bytes: " + (System.IO.File.Exists(track.Path) ? new System.IO.FileInfo(track.Path).Length : 0));
                        Audio.PlayQueue(new[] { track }, 0);
                        await Task.Delay(1500);
                        log.AppendLine("playback state: playing=" + Audio.IsPlaying + " duration=" + Audio.Duration.TotalSeconds.ToString("0.0") + "s");
                        Audio.Stop();
                    }
                }
            }
            catch (Exception ex)
            {
                log.AppendLine("ERROR: " + ex);
            }

            try { System.IO.File.WriteAllText(file, log.ToString()); } catch { }
            Shutdown();
        }

        /* -------------------- demo content + screenshots -------------------- */

        private async void RunSeed()
        {
            var log = new System.Text.StringBuilder();
            try
            {
                LibraryStore.Init();
                var queries = new[] { "the weeknd blinding lights", "coldplay yellow", "dua lipa levitating" };
                foreach (var query in queries)
                {
                    var hits = await Catalog.SearchAsync(query);
                    var hit = hits.FirstOrDefault(h => !string.IsNullOrWhiteSpace(h.PreviewUrl));
                    if (hit == null) { log.AppendLine("no hit for " + query); continue; }

                    await Downloader.EnqueueAsync(hit);
                    for (int i = 0; i < 60; i++)
                    {
                        var job = Downloader.Jobs.FirstOrDefault();
                        if (job != null && (job.IsDone || job.IsFailed)) break;
                        await Task.Delay(400);
                    }
                    log.AppendLine(query + " -> " + Downloader.Jobs.FirstOrDefault()?.Status);
                }

                foreach (var track in LibraryStore.Tracks.Take(2).ToList())
                    LibraryStore.ToggleFavorite(track.Id);

                if (LibraryStore.Playlists.Count == 0)
                {
                    var playlist = LibraryStore.CreatePlaylist("Late night");
                    foreach (var track in LibraryStore.Tracks.Take(2).ToList())
                        LibraryStore.AddToPlaylist(playlist.Id, track.Id);
                }

                log.AppendLine("tracks: " + LibraryStore.Tracks.Count);
                log.AppendLine("playlists: " + LibraryStore.Playlists.Count);
            }
            catch (Exception ex) { log.AppendLine("ERROR " + ex); }

            try
            {
                System.IO.File.WriteAllText(
                    System.IO.Path.Combine(System.IO.Path.GetTempPath(), "mozika8-seed.txt"), log.ToString());
            }
            catch { }
            Shutdown();
        }

        private async void RunShots()
        {
            LibraryStore.Init();
            Theme.Apply("dark");
            var window = new MainWindow();
            MainWindow = window;
            window.Show();

            var dir = @"C:\Users\setup\Documents\Default Project\mozika8\screenshots";
            try { await window.CaptureScreensAsync(dir); }
            catch (Exception ex)
            {
                try
                {
                    System.IO.File.WriteAllText(
                        System.IO.Path.Combine(System.IO.Path.GetTempPath(), "mozika8-shots-error.txt"), ex.ToString());
                }
                catch { }
            }
            Shutdown();
        }
    }
}
