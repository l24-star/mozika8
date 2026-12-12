using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;

namespace Mozika8
{
    public partial class MainWindow : Window
    {
        private readonly ObservableCollection<Track> _view = new();
        private Playlist _openPlaylist;
        private Hit _resolvedHit;
        private bool _searching;
        private bool _updatingSeek;
        private Border _toast;
        private DispatcherTimer _toastTimer;
        private string _panel = "library";

        public MainWindow()
        {
            InitializeComponent();

            LibraryList.ItemsSource = _view;
            PlaylistsList.ItemsSource = LibraryStore.Playlists;
            DownloadsList.ItemsSource = Downloader.Jobs;
            Volume.Value = 0.85;
            DownloadsFolderText.Text = Downloader.MusicFolder;

            Loaded += (_, __) =>
            {
                RefreshAccount();
                Refresh();
                RefreshPlaylists();
                RefreshDownloads();
                RefreshPlayer();

                var pref = LibraryStore.Prefs.Theme;
                if (pref == "light") ThemeLight.IsChecked = true;
                else if (pref == "system") ThemeSystem.IsChecked = true;
                else ThemeDark.IsChecked = true;
            };

            LibraryStore.Changed += Refresh;
            LibraryStore.Notified += Notify;
            Audio.Changed += RefreshPlayer;
            Downloader.Jobs.CollectionChanged += (_, __) => RefreshDownloads();

            SearchResults.MouseDoubleClick += (_, __) =>
            {
                if (SearchResults.SelectedItem is Hit hit) PlayHit(hit);
            };

            SizeChanged += (_, __) => PositionToast();

            // Files can be moved or deleted while the app is open.
            Activated += (_, __) =>
            {
                if (!IsLoaded) return;
                if (LibraryStore.ValidateFiles() > 0) Refresh();
            };
        }

        /* ==================== navigation ==================== */

        private void Nav_Checked(object sender, RoutedEventArgs e)
        {
            if (!IsLoaded) return;
            switch ((sender as FrameworkElement)?.Name)
            {
                case "NavSearch": ShowPanel("search"); break;
                case "NavDownloads": ShowPanel("downloads"); break;
                case "NavPlaylists": ShowPanel("playlists"); break;
                case "NavSettings": ShowPanel("settings"); break;
                default: ShowPanel("library"); break;
            }
        }

        private void ShowPanel(string key)
        {
            _panel = key;
            LibraryPanel.Visibility = key == "library" ? Visibility.Visible : Visibility.Collapsed;
            SearchPanel.Visibility = key == "search" ? Visibility.Visible : Visibility.Collapsed;
            DownloadsPanel.Visibility = key == "downloads" ? Visibility.Visible : Visibility.Collapsed;
            PlaylistsPanel.Visibility = key == "playlists" ? Visibility.Visible : Visibility.Collapsed;
            PlaylistDetailPanel.Visibility = key == "playlistDetail" ? Visibility.Visible : Visibility.Collapsed;
            SettingsPanel.Visibility = key == "settings" ? Visibility.Visible : Visibility.Collapsed;

            if (key == "downloads") RefreshDownloads();
            if (key == "playlists") RefreshPlaylists();
            if (key == "settings") { RefreshAccount(); RefreshStorage(); }
            if (key == "search" && SearchInput.IsKeyboardFocusWithin == false)
                SearchInput.Focus();

            AnimatePanel(key);
        }

        /// <summary>Short fade + slide so navigation feels responsive without heavy effects.</summary>
        private void AnimatePanel(string key)
        {
            FrameworkElement target = key switch
            {
                "search" => SearchPanel,
                "downloads" => DownloadsPanel,
                "playlists" => PlaylistsPanel,
                "playlistDetail" => PlaylistDetailPanel,
                "settings" => SettingsPanel,
                _ => LibraryPanel
            };
            if (target == null) return;

            var slide = new TranslateTransform(0, 10);
            target.RenderTransform = slide;
            var ease = new System.Windows.Media.Animation.CubicEase
            {
                EasingMode = System.Windows.Media.Animation.EasingMode.EaseOut
            };
            target.BeginAnimation(OpacityProperty, new System.Windows.Media.Animation.DoubleAnimation(0, 1,
                TimeSpan.FromMilliseconds(180)) { EasingFunction = ease });
            slide.BeginAnimation(TranslateTransform.YProperty, new System.Windows.Media.Animation.DoubleAnimation(10, 0,
                TimeSpan.FromMilliseconds(240)) { EasingFunction = ease });
        }

        /* ==================== library ==================== */

        private void Refresh()
        {
            if (!IsLoaded) return;

            foreach (var t in LibraryStore.Tracks)
                t.IsCurrent = Audio.Current != null && t.Id == Audio.Current.Id;

            IEnumerable<Track> source = LibraryStore.Tracks;
            if (ChipFavorites.IsChecked == true)
                source = LibraryStore.Tracks.Where(t => t.IsFavorite);
            else if (ChipRecent.IsChecked == true)
                source = LibraryStore.History.Select(LibraryStore.ById).Where(t => t != null);

            var list = source.ToList();
            _view.Clear();
            foreach (var t in list) _view.Add(t);

            StatTracks.Text = LibraryStore.Tracks.Count.ToString();
            StatPlaylists.Text = LibraryStore.Playlists.Count.ToString();
            StatFavorites.Text = LibraryStore.Favorites.Count.ToString();

            LibraryEmpty.Visibility = _view.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
            RefreshPlaylists();
            RefreshStorage();
            RefreshPlayer();
        }

        private void Filter_Checked(object sender, RoutedEventArgs e)
        {
            if (!IsLoaded) return;
            Refresh();
        }

        private void Import_Click(object sender, RoutedEventArgs e)
        {
            var dlg = new OpenFileDialog
            {
                Title = "Import audio into MOZIKA 8",
                Multiselect = true,
                Filter = "Audio files|*.mp3;*.m4a;*.aac;*.wav;*.ogg;*.oga;*.flac;*.opus;*.wma;*.aiff;*.aif|All files|*.*"
            };
            if (dlg.ShowDialog(this) != true) return;

            int added = 0;
            foreach (var file in dlg.FileNames)
            {
                var track = new Track
                {
                    Path = file,
                    Source = "local",
                    Title = Path.GetFileNameWithoutExtension(file)
                };
                try
                {
                    using var tag = TagLib.File.Create(file);
                    if (!string.IsNullOrWhiteSpace(tag.Tag.Title)) track.Title = tag.Tag.Title;
                    track.Artist = tag.Tag.FirstPerformer ?? "";
                    track.Album = tag.Tag.Album ?? "";
                    if (tag.Properties.Duration.TotalMilliseconds > 0)
                        track.DurationMs = (long)tag.Properties.Duration.TotalMilliseconds;
                    if (tag.Tag.Pictures != null && tag.Tag.Pictures.Length > 0)
                    {
                        var bytes = tag.Tag.Pictures[0].Data.Data;
                        if (bytes != null && bytes.Length > 0)
                            track.Artwork = SaveArtwork(bytes);
                    }
                }
                catch { }

                if (LibraryStore.AddTrack(track)) added++;
            }

            Notify(added == 0
                ? "Those files are already in your library."
                : $"Imported {added} track(s).");
            Refresh();
        }

        private static string SaveArtwork(byte[] bytes)
        {
            try
            {
                var dir = Path.Combine(LibraryStore.DataDir, "art");
                Directory.CreateDirectory(dir);
                var file = Path.Combine(dir, Guid.NewGuid().ToString("N") + ".jpg");
                File.WriteAllBytes(file, bytes);
                return file;
            }
            catch { return ""; }
        }

        private void LibraryList_DoubleClick(object sender, MouseButtonEventArgs e)
        {
            if (LibraryList.SelectedItem is Track t) PlayTrack(t);
        }

        private void PlayAll_Click(object sender, RoutedEventArgs e)
        {
            var list = _view.ToList();
            if (list.Count == 0) { Notify("Nothing to play yet."); return; }
            Audio.PlayQueue(list, 0);
            Refresh();
        }

        private void Shuffle_Click(object sender, RoutedEventArgs e)
        {
            var list = _view.ToList();
            if (list.Count == 0) { Notify("Nothing to play yet."); return; }
            var rnd = new Random();
            list = list.OrderBy(_ => rnd.Next()).ToList();
            Audio.PlayQueue(list, 0);
            if (!Audio.Shuffle) Audio.ToggleShuffle();
            Refresh();
        }

        private void Favorite_Click(object sender, RoutedEventArgs e)
        {
            var id = (sender as FrameworkElement)?.Tag as string;
            if (string.IsNullOrWhiteSpace(id)) return;
            bool now = LibraryStore.ToggleFavorite(id);
            Notify(now ? "Added to favorites." : "Removed from favorites.");
        }

        private void PlayTrack(Track track)
        {
            if (track == null) return;
            var all = LibraryStore.Tracks.ToList();
            var index = all.FindIndex(t => t.Id == track.Id);
            Audio.PlayQueue(all, Math.Max(index, 0));
            Refresh();
        }

        private void TrackMore_Click(object sender, RoutedEventArgs e)
        {
            var id = (sender as FrameworkElement)?.Tag as string;
            var track = LibraryStore.ById(id);
            if (track == null) return;

            var menu = new ContextMenu();
            var play = new MenuItem { Header = "Play" };
            play.Click += (_, __) => PlayTrack(track);
            menu.Items.Add(play);

            var fav = new MenuItem { Header = track.IsFavorite ? "Remove from favorites" : "Add to favorites" };
            fav.Click += (_, __) => LibraryStore.ToggleFavorite(track.Id);
            menu.Items.Add(fav);

            var add = new MenuItem { Header = "Add to playlist" };
            if (LibraryStore.Playlists.Count == 0)
            {
                add.Items.Add(new MenuItem { Header = "No playlists yet", IsEnabled = false });
            }
            else
            {
                foreach (var p in LibraryStore.Playlists.ToList())
                {
                    var item = new MenuItem { Header = p.Name };
                    item.Click += (_, __) =>
                    {
                        Notify(LibraryStore.AddToPlaylist(p.Id, track.Id)
                            ? $"Added to {p.Name}."
                            : "Already in that playlist.");
                    };
                    add.Items.Add(item);
                }
            }
            menu.Items.Add(add);

            if (!string.IsNullOrWhiteSpace(track.Path) && !track.Path.StartsWith("http", StringComparison.OrdinalIgnoreCase))
            {
                var folder = new MenuItem { Header = "Show in folder" };
                folder.Click += (_, __) =>
                {
                    try { Process.Start("explorer.exe", "/select,\"" + track.Path + "\""); } catch { }
                };
                menu.Items.Add(folder);
            }

            menu.Items.Add(new Separator());
            var remove = new MenuItem { Header = "Remove from library" };
            remove.Click += (_, __) =>
            {
                if (Dialogs.Confirm(this, "Remove track",
                        $"Remove \"{track.Title}\" from MOZIKA 8? The audio file stays on this PC."))
                    LibraryStore.RemoveTrack(track.Id);
            };
            menu.Items.Add(remove);

            menu.PlacementTarget = sender as UIElement;
            menu.IsOpen = true;
        }

        /* ==================== search ==================== */

        private void SearchInput_KeyDown(object sender, KeyEventArgs e)
        {
            if (e.Key == Key.Enter) Search_Click(sender, e);
        }

        private void SearchInput_TextChanged(object sender, TextChangedEventArgs e)
        {
            if (SearchHint != null)
                SearchHint.Visibility = string.IsNullOrEmpty(SearchInput.Text)
                    ? Visibility.Visible : Visibility.Collapsed;
        }

        private async void Search_Click(object sender, RoutedEventArgs e)
        {
            if (_searching) return;
            var term = SearchInput.Text?.Trim();
            if (string.IsNullOrWhiteSpace(term))
            {
                Notify("Type a song, artist or album first.");
                return;
            }

            _searching = true;
            SearchStatusBox.Visibility = Visibility.Visible;
            SearchStatus.Text = "Searching official catalogs…";
            try
            {
                var hits = await Catalog.SearchAsync(term);
                SearchResults.ItemsSource = hits;
                if (hits.Count == 0)
                {
                    SearchStatus.Text = "No results. Check the spelling, or paste a direct audio link below.";
                    SearchEmpty.Visibility = Visibility.Visible;
                }
                else
                {
                    SearchStatusBox.Visibility = Visibility.Collapsed;
                    SearchEmpty.Visibility = Visibility.Collapsed;
                }
            }
            catch (Exception ex)
            {
                SearchStatus.Text = "Search failed: " + ex.Message;
            }
            finally { _searching = false; }
        }

        private void HitPreview_Click(object sender, RoutedEventArgs e)
        {
            if ((sender as FrameworkElement)?.DataContext is Hit hit) PlayHit(hit);
        }

        private void PlayHit(Hit hit)
        {
            Audio.PlayExternal(hit);
            RefreshPlayer();
        }

        private async void HitSave_Click(object sender, RoutedEventArgs e)
        {
            if ((sender as FrameworkElement)?.DataContext is not Hit hit) return;
            Notify("Saving " + hit.Title + "…");
            await Downloader.EnqueueAsync(hit);
            ShowPanel("downloads");
            NavDownloads.IsChecked = true;
            RefreshDownloads();
        }

        private void LinkInput_KeyDown(object sender, KeyEventArgs e)
        {
            if (e.Key == Key.Enter) Resolve_Click(sender, e);
        }

        private void LinkInput_TextChanged(object sender, TextChangedEventArgs e)
        {
            if (LinkHint != null)
                LinkHint.Visibility = string.IsNullOrEmpty(LinkInput.Text)
                    ? Visibility.Visible : Visibility.Collapsed;
        }

        private async void Resolve_Click(object sender, RoutedEventArgs e)
        {
            var raw = LinkInput.Text?.Trim();
            if (string.IsNullOrWhiteSpace(raw)) { Notify("Paste a link first."); return; }

            LinkResolveButton.IsEnabled = false;
            LinkCard.Visibility = Visibility.Visible;
            LinkError.Visibility = Visibility.Collapsed;
            LinkNotice.Visibility = Visibility.Collapsed;
            LinkTitle.Text = "Reading link…";
            LinkMeta.Text = "";
            LinkKind.Text = "";
            LinkOpen.Visibility = Visibility.Collapsed;
            _resolvedHit = null;

            try
            {
                var result = await Catalog.ResolveAsync(raw);
                if (result.Hit == null)
                {
                    LinkTitle.Text = "Link not supported";
                    LinkError.Text = result.Error;
                    LinkError.Visibility = Visibility.Visible;
                    LinkPreview.IsEnabled = false;
                    LinkSave.IsEnabled = false;
                    return;
                }

                _resolvedHit = result.Hit;
                LinkTitle.Text = string.IsNullOrWhiteSpace(result.Hit.Title) ? "Direct audio" : result.Hit.Title;
                LinkMeta.Text = result.Hit.Subtitle;
                LinkKind.Text = result.Hit.KindText;
                LinkPreview.Content = result.Hit.IsPreview ? "Play preview" : "Play";
                LinkPreview.IsEnabled = result.Hit.CanPlay;
                LinkSave.IsEnabled = result.Hit.CanSave;
                LinkSave.ToolTip = result.Hit.CanSave
                    ? "Save the audio file this link points to"
                    : "This page has no authorized audio file to save";
                LinkOpen.Visibility = !result.Hit.CanSave && !string.IsNullOrWhiteSpace(result.Hit.PageUrl)
                    ? Visibility.Visible : Visibility.Collapsed;
                LinkNotice.Text = result.Hit.Notice;
                LinkNotice.Visibility = string.IsNullOrWhiteSpace(result.Hit.Notice)
                    ? Visibility.Collapsed : Visibility.Visible;
                var brush = new ArtworkBrushConverter()
                    .Convert(result.Hit.Artwork, typeof(ImageBrush), null, System.Globalization.CultureInfo.InvariantCulture);
                LinkArt.Fill = brush as Brush ?? (Brush)Application.Current.Resources["SurfaceBrush"];
            }
            finally { LinkResolveButton.IsEnabled = true; }
        }

        private void LinkPreview_Click(object sender, RoutedEventArgs e)
        {
            if (_resolvedHit == null) return;
            PlayHit(_resolvedHit);
        }

        private void LinkOpen_Click(object sender, RoutedEventArgs e)
        {
            var url = _resolvedHit?.PageUrl;
            if (string.IsNullOrWhiteSpace(url)) return;
            try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); }
            catch (Exception ex) { Notify("Could not open the link: " + ex.Message); }
        }

        private async void LinkSave_Click(object sender, RoutedEventArgs e)
        {
            if (_resolvedHit == null) return;
            if (!_resolvedHit.CanSave)
            {
                Notify(string.IsNullOrWhiteSpace(_resolvedHit.Notice)
                    ? "This link has no authorized audio file to save."
                    : _resolvedHit.Notice);
                return;
            }
            Notify("Saving " + _resolvedHit.Title + "…");
            await Downloader.EnqueueAsync(_resolvedHit);
        }

        /* ==================== downloads ==================== */

        private void RefreshDownloads()
        {
            if (!IsLoaded) return;
            DownloadsEmpty.Visibility = Downloader.Jobs.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        }

        private void OpenFolder_Click(object sender, RoutedEventArgs e)
        {
            try
            {
                Directory.CreateDirectory(Downloader.MusicFolder);
                Process.Start("explorer.exe", "\"" + Downloader.MusicFolder + "\"");
            }
            catch (Exception ex) { Notify("Could not open the folder: " + ex.Message); }
        }

        private void ClearDone_Click(object sender, RoutedEventArgs e)
        {
            Downloader.ClearFinished();
            RefreshDownloads();
        }

        private void DownloadCancel_Click(object sender, RoutedEventArgs e)
        {
            if ((sender as FrameworkElement)?.DataContext is DownloadJob job) job.Cancel();
        }

        private void DownloadPlay_Click(object sender, RoutedEventArgs e)
        {
            if ((sender as FrameworkElement)?.DataContext is not DownloadJob job) return;
            var track = LibraryStore.ById(job.TrackId);
            if (track == null)
            {
                Notify("That file is no longer in your library.");
                return;
            }
            PlayTrack(track);
        }

        /* ==================== playlists ==================== */

        private void RefreshPlaylists()
        {
            if (!IsLoaded) return;
            PlaylistsEmpty.Visibility = LibraryStore.Playlists.Count == 0
                ? Visibility.Visible : Visibility.Collapsed;
            if (_openPlaylist != null) RefreshDetail();
        }

        private void NewPlaylist_Click(object sender, RoutedEventArgs e)
        {
            var name = Dialogs.Prompt(this, "New playlist", "Playlist name");
            if (string.IsNullOrWhiteSpace(name)) return;
            var p = LibraryStore.CreatePlaylist(name);
            OpenPlaylist(p);
        }

        private void PlaylistsList_DoubleClick(object sender, MouseButtonEventArgs e)
        {
            if (PlaylistsList.SelectedItem is Playlist p) OpenPlaylist(p);
        }

        private void PlaylistsList_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (!IsLoaded) return;
            if (PlaylistsList.SelectedItem is Playlist p && _panel == "playlists") OpenPlaylist(p);
        }

        private void OpenPlaylist(Playlist p)
        {
            _openPlaylist = p;
            ShowPanel("playlistDetail");
            DetailTitle.Text = p.Name;
            RefreshDetail();
        }

        private void RefreshDetail()
        {
            if (_openPlaylist == null) return;
            var tracks = _openPlaylist.TrackIds.Select(LibraryStore.ById).Where(t => t != null).ToList();
            DetailList.ItemsSource = tracks;
            DetailCount.Text = tracks.Count + " track(s)";
            DetailEmpty.Visibility = tracks.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
            DetailTitle.Text = _openPlaylist.Name;
        }

        private void PlaylistBack_Click(object sender, RoutedEventArgs e)
        {
            _openPlaylist = null;
            PlaylistsList.SelectedItem = null;
            ShowPanel("playlists");
        }

        private void PlaylistRename_Click(object sender, RoutedEventArgs e)
        {
            if (_openPlaylist == null) return;
            var name = Dialogs.Prompt(this, "Rename playlist", "Playlist name", _openPlaylist.Name);
            if (string.IsNullOrWhiteSpace(name)) return;
            _openPlaylist.Name = name.Trim();
            LibraryStore.Save();
            LibraryStore.Raise();
            RefreshDetail();
        }

        private void PlaylistDelete_Click(object sender, RoutedEventArgs e)
        {
            if (_openPlaylist == null) return;
            if (!Dialogs.Confirm(this, "Delete playlist",
                    $"Delete \"{_openPlaylist.Name}\"? The tracks stay in your library.")) return;
            LibraryStore.DeletePlaylist(_openPlaylist.Id);
            PlaylistBack_Click(sender, e);
        }

        private void PlaylistPlay_Click(object sender, RoutedEventArgs e)
        {
            if (_openPlaylist == null) return;
            var tracks = _openPlaylist.TrackIds.Select(LibraryStore.ById).Where(t => t != null).ToList();
            if (tracks.Count == 0) { Notify("This playlist is empty."); return; }
            Audio.PlayQueue(tracks, 0);
            Refresh();
        }

        private void DetailRemove_Click(object sender, RoutedEventArgs e)
        {
            if (_openPlaylist == null) return;
            if ((sender as FrameworkElement)?.DataContext is not Track track) return;
            LibraryStore.RemoveFromPlaylist(_openPlaylist.Id, track.Id);
            RefreshDetail();
        }

        private void DetailMoveUp_Click(object sender, RoutedEventArgs e) => MoveDetail(sender, -1);
        private void DetailMoveDown_Click(object sender, RoutedEventArgs e) => MoveDetail(sender, 1);

        private void MoveDetail(object sender, int delta)
        {
            if (_openPlaylist == null) return;
            var id = (sender as FrameworkElement)?.Tag as string;
            if (string.IsNullOrWhiteSpace(id)) return;
            LibraryStore.MoveInPlaylist(_openPlaylist.Id, id, delta);
            RefreshDetail();
        }

        private void DetailList_MouseDoubleClick(object sender, MouseButtonEventArgs e)
        {
            if (_openPlaylist == null) return;
            if (DetailList.SelectedItem is not Track track) return;
            var tracks = _openPlaylist.TrackIds.Select(LibraryStore.ById).Where(t => t != null).ToList();
            var index = tracks.FindIndex(t => t.Id == track.Id);
            if (index < 0) return;
            Audio.PlayQueue(tracks, index);
        }

        /* ==================== settings ==================== */

        private void Theme_Checked(object sender, RoutedEventArgs e)
        {
            if (!IsLoaded) return;
            string theme =
                sender == ThemeLight ? "light" :
                sender == ThemeSystem ? "system" : "dark";
            LibraryStore.SetTheme(theme);
            var resolved = theme == "system" ? (IsSystemDark() ? "dark" : "light") : theme;
            Theme.Apply(resolved);
            RefreshPlayer();
        }

        private static bool IsSystemDark()
        {
            try
            {
                using var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(
                    @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
                if (key?.GetValue("AppsUseLightTheme") is int i) return i == 0;
            }
            catch { }
            return true;
        }

        private void RefreshStorage()
        {
            if (!IsLoaded) return;
            StorageTracks.Text = LibraryStore.Tracks.Count.ToString();
            StoragePlaylists.Text = LibraryStore.Playlists.Count.ToString();
            var bytes = LibraryStore.StorageBytes();
            StorageBytes.Text = bytes >= 1073741824
                ? (bytes / 1073741824.0).ToString("0.00") + " GB"
                : (bytes / 1048576.0).ToString("0.0") + " MB";
        }

        private void RefreshAccount()
        {
            if (!IsLoaded) return;
            bool signed = CloudSync.SignedIn;
            string who = signed
                ? (string.IsNullOrWhiteSpace(CloudSync.Email) ? "Google account" : CloudSync.Email)
                : "Local library";
            string sub = signed
                ? "Playlists, favorites and history sync across your devices."
                : "Everything stays on this PC. Sync is optional.";

            SideAccountName.Text = who;
            SideAccountSub.Text = sub;
            SideAccountButton.Content = signed ? "Sync now" : "Sign in with Google";
            SideSyncButton.Visibility = signed ? Visibility.Visible : Visibility.Collapsed;
            SideSignOutButton.Visibility = signed ? Visibility.Visible : Visibility.Collapsed;

            SettingsAccount.Text = who;
            SettingsEmail.Text = signed
                ? "Signed in. Only playlists, favorites and history are synced."
                : "Cloud sync is optional. The app works fully offline.";
            SettingsStatus.Text = LibraryStore.Prefs.LastSync > 0
                ? "Last sync " + DateTimeOffset.FromUnixTimeMilliseconds(LibraryStore.Prefs.LastSync)
                    .ToLocalTime().ToString("MMM d, HH:mm")
                : "";
            SettingsSignIn.Content = signed ? "Sign in again" : "Continue with Google";
            SettingsSync.Visibility = signed ? Visibility.Visible : Visibility.Collapsed;
            SettingsSignOut.Visibility = signed ? Visibility.Visible : Visibility.Collapsed;

            if (!Config.Configured)
            {
                SideAccountSub.Text = "Not set up in this build. Your music and playlists stay on this PC.";
                SideAccountButton.Content = "Setup needed";
                SettingsSignIn.Content = "Setup needed";
                SettingsEmail.Text = "Google sign-in is optional and not configured in this build.";
                SettingsStatus.Text = "To enable sign-in and sync, set SupabaseUrl and SupabaseAnonKey in Config.cs " +
                                      "and rebuild. See docs/supabase.sql. Everything else works offline.";
            }
        }

        private async void Account_Click(object sender, RoutedEventArgs e)
        {
            if (CloudSync.SignedIn)
            {
                await CloudSync.SyncNowAsync();
                RefreshAccount();
                return;
            }
            var ok = await CloudSync.SignInAsync();
            RefreshAccount();
            if (ok) Refresh();
        }

        private async void Sync_Click(object sender, RoutedEventArgs e)
        {
            Notify("Syncing…");
            await CloudSync.SyncNowAsync();
            RefreshAccount();
            Refresh();
        }

        private void SignOut_Click(object sender, RoutedEventArgs e)
        {
            CloudSync.SignOut();
            RefreshAccount();
            Notify("Signed out. Your library stays on this PC.");
        }

        /* ==================== player ==================== */

        private void RefreshPlayer()
        {
            if (!IsLoaded) return;

            var cur = Audio.Current;
            PlayerTitle.Text = cur?.Title ?? "Nothing playing";
            PlayerArtist.Text = cur == null
                ? "Choose a track to start"
                : (string.IsNullOrWhiteSpace(cur.Artist) ? "Unknown artist" : cur.Artist);
            PlayerQueueInfo.Text = Audio.Queue.Count > 1
                ? $"{Audio.Index + 1} / {Audio.Queue.Count}" + (Audio.Shuffle ? " · shuffle" : "")
                : "";
            PlayerState.Text = cur == null || cur.IsMissing ? "" : Audio.StateLabel;

            SetPlaybackVisual(Audio.IsPlaying);

            BtnPlay.Content = Audio.IsPlaying ? "\uE769" : "\uE768";
            BtnShuffle.Foreground = Audio.Shuffle ? Theme.Brush("RedBrush") : Theme.Brush("MutedBrush");
            BtnRepeat.Content = "\uE8EE";
            BtnRepeat.Foreground = Audio.Repeat > 0 ? Theme.Brush("RedBrush") : Theme.Brush("MutedBrush");
            PlayerFav.Content = cur != null && LibraryStore.Favorites.Contains(cur.Id) ? "♥" : "♡";
            PlayerFav.Foreground = cur != null && LibraryStore.Favorites.Contains(cur.Id)
                ? Theme.Brush("RedBrush") : Theme.Brush("MutedBrush");

            if (cur == null)
            {
                PlayerArt.Fill = Theme.Brush("Surface2Brush");
            }
            else
            {
                var brush = new ArtworkBrushConverter()
                    .Convert(cur.Artwork, typeof(ImageBrush), null, System.Globalization.CultureInfo.InvariantCulture);
                PlayerArt.Fill = brush as Brush ?? Theme.Brush("Surface2Brush");
            }

            var pos = Audio.Position;
            var dur = Audio.Duration;
            SeekCurrent.Text = Fmt(pos);
            SeekDuration.Text = Fmt(dur);

            if (!Seek.IsMouseCaptureWithin)
            {
                _updatingSeek = true;
                Seek.Maximum = Math.Max(dur.TotalSeconds, 1);
                Seek.Value = Math.Min(pos.TotalSeconds, Seek.Maximum);
                _updatingSeek = false;
            }

            foreach (var t in LibraryStore.Tracks)
                t.IsCurrent = cur != null && t.Id == cur.Id;
        }

        private static string Fmt(TimeSpan t) => $"{(int)t.TotalMinutes}:{t.Seconds:00}";

        private bool _eqOn;

        /// <summary>Starts the visualizer only while audio is really playing.</summary>
        private void SetPlaybackVisual(bool playing)
        {
            if (playing == _eqOn) return;
            _eqOn = playing;
            var eq = (System.Windows.Media.Animation.Storyboard)Resources["EqPlaying"];
            try
            {
                if (playing) eq.Begin(this, true);
                else eq.Stop(this);
            }
            catch { }
        }

        private void PlayPause_Click(object sender, RoutedEventArgs e)
        {
            if (Audio.Current == null)
            {
                if (_view.Count > 0) { PlayTrack(_view[0]); return; }
                Notify("Add music to your library first.");
                return;
            }
            Audio.Toggle();
        }

        private void Prev_Click(object sender, RoutedEventArgs e) => Audio.Prev();
        private void Next_Click(object sender, RoutedEventArgs e) => Audio.Next();
        private void ShuffleToggle_Click(object sender, RoutedEventArgs e) => Audio.ToggleShuffle();
        private void Repeat_Click(object sender, RoutedEventArgs e) => Audio.CycleRepeat();

        private void PlayerFavorite_Click(object sender, RoutedEventArgs e)
        {
            var cur = Audio.Current;
            if (cur == null) return;
            if (cur.Id.StartsWith("ext:"))
            {
                Notify("Save this track first to add it to favorites.");
                return;
            }
            LibraryStore.ToggleFavorite(cur.Id);
        }

        private void Seek_ValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
        {
            if (_updatingSeek || !IsLoaded) return;
            if (Audio.Duration.TotalSeconds <= 0) return;
            Audio.Seek(TimeSpan.FromSeconds(e.NewValue));
        }

        private void Volume_ValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
        {
            if (!IsLoaded) return;
            Audio.Volume = e.NewValue;
        }

        /* ==================== keyboard ==================== */

        private void Window_PreviewKeyDown(object sender, KeyEventArgs e)
        {
            bool typing = Keyboard.FocusedElement is TextBox;

            if (e.Key == Key.F && Keyboard.Modifiers == ModifierKeys.Control)
            {
                NavSearch.IsChecked = true;
                SearchInput.Focus();
                e.Handled = true;
                return;
            }

            if (e.Key == Key.I && Keyboard.Modifiers == ModifierKeys.Control)
            {
                Import_Click(sender, e);
                e.Handled = true;
                return;
            }

            if (typing) return;

            if (e.Key == Key.Space)
            {
                PlayPause_Click(sender, e);
                e.Handled = true;
            }
            else if (e.Key == Key.MediaPlayPause)
            {
                PlayPause_Click(sender, e);
                e.Handled = true;
            }
        }

        /* ==================== toast ==================== */

        public void Notify(string message)
        {
            if (string.IsNullOrWhiteSpace(message)) return;
            if (!Dispatcher.CheckAccess())
            {
                Dispatcher.BeginInvoke(new Action(() => Notify(message)));
                return;
            }
            if (!IsLoaded) return;

            if (_toast == null)
            {
                _toast = new Border
                {
                    CornerRadius = new CornerRadius(12),
                    Padding = new Thickness(18, 11, 18, 11),
                    HorizontalAlignment = HorizontalAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Bottom,
                    Visibility = Visibility.Collapsed,
                    IsHitTestVisible = false
                };
                var text = new TextBlock { FontSize = 12.5 };
                text.SetResourceReference(TextBlock.ForegroundProperty, "TextBrush");
                _toast.Child = text;
                Grid.SetRowSpan(_toast, 2);
                _toast.SetResourceReference(Border.BackgroundProperty, "Surface2Brush");
                _toast.SetResourceReference(Border.BorderBrushProperty, "BorderBrush");
                _toast.BorderThickness = new Thickness(1);
                ((Grid)Content).Children.Add(_toast);

                _toastTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(3.4) };
                _toastTimer.Tick += (_, __) =>
                {
                    _toastTimer.Stop();
                    if (_toast != null) _toast.Visibility = Visibility.Collapsed;
                };
            }

            ((TextBlock)_toast.Child).Text = message;
            _toast.Visibility = Visibility.Visible;
            PositionToast();
            _toastTimer.Stop();
            _toastTimer.Start();
        }

        private void PositionToast()
        {
            if (_toast == null) return;
            _toast.Margin = new Thickness(0, 0, 0, 118);
        }

        /* -------------------- screenshots for the site -------------------- */

        public async Task CaptureScreensAsync(string dir)
        {
            Directory.CreateDirectory(dir);
            await Task.Delay(600);

            NavLibrary.IsChecked = true;
            await Task.Delay(250);
            await Shot(dir, "windows-library.png");

            NavSearch.IsChecked = true;
            SearchInput.Text = "daft punk";
            await Task.Delay(200);
            Search_Click(this, new RoutedEventArgs());
            await Task.Delay(3200);
            await Shot(dir, "windows-search.png");

            NavDownloads.IsChecked = true;
            await Task.Delay(300);
            await Shot(dir, "windows-downloads.png");

            NavPlaylists.IsChecked = true;
            await Task.Delay(300);
            await Shot(dir, "windows-playlists.png");

            if (LibraryStore.Playlists.Count > 0)
            {
                OpenPlaylist(LibraryStore.Playlists[0]);
                await Task.Delay(300);
                await Shot(dir, "windows-playlist.png");
                PlaylistsList.SelectedItem = null;
                ShowPanel("playlists");
            }

            NavSettings.IsChecked = true;
            await Task.Delay(300);
            await Shot(dir, "windows-settings.png");

            NavLibrary.IsChecked = true;
            if (_view.Count > 0)
            {
                PlayTrack(_view[0]);
                await Task.Delay(1600);
                await Shot(dir, "windows-player.png");
            }
        }

        private async Task Shot(string dir, string name)
        {
            await Dispatcher.InvokeAsync(() => { }, DispatcherPriority.Loaded);
            UpdateLayout();
            var dpi = VisualTreeHelper.GetDpi(this);
            var bitmap = new RenderTargetBitmap(
                (int)(ActualWidth * dpi.DpiScaleX),
                (int)(ActualHeight * dpi.DpiScaleY),
                96 * dpi.DpiScaleX,
                96 * dpi.DpiScaleY,
                PixelFormats.Pbgra32);
            bitmap.Render(this);

            var encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(bitmap));

            // Render into a temp file first: browsers / antivirus can hold a
            // short-lived handle on the previous PNG and block File.Create.
            var temp = Path.Combine(Path.GetTempPath(), "mozika8-shot-" + name);
            using (var stream = File.Create(temp))
                encoder.Save(stream);

            var target = Path.Combine(dir, name);
            for (var attempt = 0; ; attempt++)
            {
                try
                {
                    File.Copy(temp, target, true);
                    break;
                }
                catch (IOException) when (attempt < 12)
                {
                    await Task.Delay(250);
                }
                catch (UnauthorizedAccessException) when (attempt < 12)
                {
                    await Task.Delay(250);
                }
            }

            try { File.Delete(temp); } catch { }
        }
    }
}
