// Blood and Sand launcher. Keeps the game in %LOCALAPPDATA%\BloodAndSand up to date from GitHub, then starts it.
// Builds with the C# compiler that ships with Windows, so stick to C# 5.
// Options: --no-launch (update only), --dir=<folder>. Anything else is passed to the game.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Reflection;
using System.Security.Cryptography;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Blood and Sand Launcher")]
[assembly: AssemblyVersion("1.0.0.0")]

class Item { public string Hash; public long Size; public string Name; }

class Launcher : Form
{
    const string From = "https://github.com/aleinin/blood-and-sand/releases/latest/download/";
    const string Game = "BloodAndSand.exe";
    // The only files a release may place in the game folder.
    static readonly string[] Allowed = { Game, "BloodAndSand.pck" };

    readonly string dir;
    readonly bool launch;
    readonly string gameArgs;
    readonly Label status = new Label();
    readonly Panel bar = new Panel();
    readonly Panel fill = new Panel();
    readonly Button retry = new Button();
    public int Code = 0;

    Launcher(string dir, bool launch, string gameArgs)
    {
        this.dir = dir; this.launch = launch; this.gameArgs = gameArgs;
        Text = "Blood and Sand";
        ClientSize = new Size(480, 210);
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        BackColor = Color.FromArgb(29, 19, 12);
        var title = new Label { Text = "BLOOD AND SAND", ForeColor = Color.FromArgb(226, 170, 74), Font = new Font("Segoe UI", 24, FontStyle.Bold),
            TextAlign = ContentAlignment.MiddleCenter, Bounds = new Rectangle(0, 18, 480, 56) };
        status.ForeColor = Color.FromArgb(242, 230, 207);
        status.Font = new Font("Segoe UI", 10.5f);
        status.TextAlign = ContentAlignment.MiddleCenter;
        status.Bounds = new Rectangle(20, 80, 440, 48);
        bar.BackColor = Color.FromArgb(14, 9, 6);
        bar.Bounds = new Rectangle(40, 140, 400, 14);
        fill.BackColor = Color.FromArgb(163, 34, 28);
        fill.Bounds = new Rectangle(0, 0, 0, 14);
        bar.Controls.Add(fill);
        retry.Text = "Try again";
        retry.ForeColor = Color.FromArgb(242, 230, 207);
        retry.BackColor = Color.FromArgb(74, 21, 18);
        retry.FlatStyle = FlatStyle.Flat;
        retry.Bounds = new Rectangle(180, 164, 120, 32);
        retry.Visible = false;
        retry.Click += delegate { Begin(); };
        Controls.AddRange(new Control[] { title, status, bar, retry });
        Shown += delegate { Begin(); };
    }

    void Begin()
    {
        retry.Visible = false;
        var t = new Thread(Work);
        t.IsBackground = true;
        t.Start();
    }

    void Say(string text, double part)
    {
        if (IsDisposed) return;
        try { BeginInvoke((Action)delegate { status.Text = text; fill.Width = (int)(400 * Math.Max(0, Math.Min(1, part))); }); }
        catch (InvalidOperationException) { }
    }

    void Work()
    {
        string problem = null;
        try { Update(); }
        catch (Exception e) { problem = e.Message; }
        bool playable = Array.TrueForAll(Allowed, delegate(string n) { return File.Exists(Path.Combine(dir, n)); });
        Code = problem == null ? 0 : 1;
        if (problem != null && !playable)
        {
            Say("Could not download the game. Check your connection.\n" + problem, 0);
            if (!launch) { Close2(); return; }
            BeginInvoke((Action)delegate { retry.Visible = true; });
            return;
        }
        if (problem != null) { Say("Could not update, so starting the version you have.\n" + problem, 1); Thread.Sleep(launch ? 2500 : 0); }
        if (launch)
        {
            Say("Starting...", 1);
            try { Process.Start(new ProcessStartInfo(Path.Combine(dir, Game), gameArgs) { WorkingDirectory = dir, UseShellExecute = false }); }
            catch (Exception e) { Say("Could not start the game.\n" + e.Message, 0); BeginInvoke((Action)delegate { retry.Visible = true; }); return; }
            Thread.Sleep(900);
        }
        Close2();
    }

    void Close2() { try { BeginInvoke((Action)Close); } catch (InvalidOperationException) { } }

    new void Update()
    {
        Say("Checking for updates...", 0);
        Directory.CreateDirectory(dir);
        string version;
        List<Item> items = ReadManifest(out version);
        var needed = items.FindAll(delegate(Item i) { return HashOf(Path.Combine(dir, i.Name)) != i.Hash; });
        if (needed.Count == 0) { Say("Version " + version + " is up to date.", 1); return; }
        long total = 0, done = 0;
        foreach (var i in needed) total += i.Size;
        // Fetch and check everything first, so a broken download never damages the installed game.
        foreach (var i in needed)
        {
            Download(i, version, total, done);
            done += i.Size;
        }
        Say("Installing version " + version + "...", 1);
        foreach (var i in needed)
        {
            string to = Path.Combine(dir, i.Name);
            try { if (File.Exists(to)) File.Delete(to); }
            catch (Exception) { throw new Exception("The game is still running. Close it, then open the launcher again."); }
            File.Move(to + ".new", to);
        }
    }

    static List<Item> ReadManifest(out string version)
    {
        string text;
        using (var r = Open("manifest.txt")) using (var s = new StreamReader(r.GetResponseStream())) text = s.ReadToEnd();
        version = "";
        var items = new List<Item>();
        foreach (var raw in text.Split('\n'))
        {
            var p = raw.Trim().Split(' ');
            if (p.Length == 2 && p[0] == "version") version = p[1];
            long size;
            if (p.Length == 3 && p[0].Length == 64 && long.TryParse(p[1], out size) && Array.IndexOf(Allowed, p[2]) >= 0)
                items.Add(new Item { Hash = p[0].ToLowerInvariant(), Size = size, Name = p[2] });
        }
        if (version == "" || items.Count != Allowed.Length) throw new Exception("The update information could not be read.");
        return items;
    }

    static HttpWebResponse Open(string asset)
    {
        var q = (HttpWebRequest)WebRequest.Create(From + asset);
        q.UserAgent = "BloodAndSandLauncher";
        q.Timeout = 15000;
        q.ReadWriteTimeout = 30000;
        return (HttpWebResponse)q.GetResponse();
    }

    void Download(Item i, string version, long total, long before)
    {
        string to = Path.Combine(dir, i.Name) + ".new";
        long got = 0;
        using (var r = Open(i.Name + ".gz"))
        using (var z = new GZipStream(r.GetResponseStream(), CompressionMode.Decompress))
        using (var f = File.Create(to))
        {
            var b = new byte[1 << 16];
            int n;
            while ((n = z.Read(b, 0, b.Length)) > 0)
            {
                got += n;
                if (got > i.Size) throw new Exception("The download did not match. Try again in a minute.");
                f.Write(b, 0, n);
                Say("Downloading version " + version + "   " + (before + got) * 100 / Math.Max(1, total) + "%", (double)(before + got) / Math.Max(1, total));
            }
        }
        if (HashOf(to) != i.Hash) { File.Delete(to); throw new Exception("The download did not match. Try again in a minute."); }
    }

    static string HashOf(string path)
    {
        if (!File.Exists(path)) return "";
        using (var sha = SHA256.Create()) using (var f = File.OpenRead(path))
            return BitConverter.ToString(sha.ComputeHash(f)).Replace("-", "").ToLowerInvariant();
    }

    [STAThread]
    static int Main(string[] args)
    {
        ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
        string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "BloodAndSand");
        bool launch = true;
        var rest = new List<string>();
        foreach (var a in args)
        {
            if (a == "--no-launch") launch = false;
            else if (a.StartsWith("--dir=")) dir = Path.GetFullPath(a.Substring(6));
            else rest.Add(a.Contains(" ") ? "\"" + a + "\"" : a);
        }
        bool first;
        using (new Mutex(true, "BloodAndSandLauncher", out first))
        {
            if (!first) return 0;
            Application.EnableVisualStyles();
            var form = new Launcher(dir, launch, string.Join(" ", rest.ToArray()));
            Application.Run(form);
            return form.Code;
        }
    }
}
