using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace RimeMascot
{
    internal struct RECT { public int L, T, R, B; }
    internal struct POINT { public int X, Y; }
    internal struct SIZE { public int CX, CY; }
    internal struct BLENDFUNCTION { public byte Op, Flags, Alpha, Format; }

    internal delegate bool EnumProc(IntPtr h, IntPtr p);

    internal static class N
    {
        public const int LOGPIXELSX = 88;
        public const uint SWP_NOACTIVATE = 16;
        public const uint ULW_ALPHA = 2;
        public const byte AC_SRC_OVER = 0;
        public const byte AC_SRC_ALPHA = 1;
        public static readonly IntPtr DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = (IntPtr)(-4);
        public static readonly IntPtr HWND_TOPMOST = (IntPtr)(-1);

        [DllImport("user32.dll")]
        public static extern bool EnumWindows(EnumProc cb, IntPtr p);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        public static extern int GetClassNameW(IntPtr h, StringBuilder sb, int n);
        [DllImport("user32.dll")]
        public static extern bool IsWindowVisible(IntPtr h);
        [DllImport("user32.dll")]
        public static extern bool IsWindow(IntPtr h);
        [DllImport("user32.dll")]
        public static extern bool GetWindowRect(IntPtr h, out RECT r);
        [DllImport("user32.dll")]
        public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        [DllImport("user32.dll")]
        public static extern int GetWindowLong(IntPtr h, int idx);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        public static extern int GetWindowTextLength(IntPtr h);
        [DllImport("user32.dll")]
        public static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")]
        public static extern IntPtr GetDC(IntPtr h);
        [DllImport("user32.dll")]
        public static extern int ReleaseDC(IntPtr h, IntPtr dc);
        [DllImport("user32.dll")]
        public static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr hdcDst, ref POINT dst, ref SIZE size, IntPtr hdcSrc, ref POINT src, uint crKey, ref BLENDFUNCTION blend, uint flags);
        [DllImport("user32.dll")]
        public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
        [DllImport("user32.dll")]
        public static extern bool SetProcessDPIAware();
        [DllImport("user32.dll")]
        public static extern IntPtr SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);

        [DllImport("gdi32.dll")]
        public static extern IntPtr CreateCompatibleDC(IntPtr hdc);
        [DllImport("gdi32.dll")]
        public static extern bool DeleteDC(IntPtr hdc);
        [DllImport("gdi32.dll")]
        public static extern IntPtr SelectObject(IntPtr hdc, IntPtr obj);
        [DllImport("gdi32.dll")]
        public static extern bool DeleteObject(IntPtr obj);
        [DllImport("gdi32.dll")]
        public static extern int GetDeviceCaps(IntPtr hdc, int idx);
    }

    internal sealed class Skin
    {
        public string Name;
        public string Dir;
        public int Cell;
        public int FrameMs;
        public float AnchorRX = 92f;
        public float AnchorBY = 110f;
        public Dictionary<string, List<Bitmap>> Cache = new Dictionary<string, List<Bitmap>>();

        public Skin(string name, string dir, int cell, int frameMs)
        {
            Name = name;
            Dir = dir;
            Cell = cell;
            FrameMs = frameMs;
            LoadAnchor();
        }

        void LoadAnchor()
        {
            try
            {
                string path = Path.Combine(Dir, "anchors.txt");
                if (!File.Exists(path)) return;
                string[] lines = File.ReadAllLines(path);
                for (int i = 0; i < lines.Length; i++)
                {
                    string[] parts = lines[i].Split(' ');
                    if (parts.Length >= 5 && parts[0] == "idle")
                    {
                        float a = float.Parse(parts[1], CultureInfo.InvariantCulture);
                        float b = float.Parse(parts[2], CultureInfo.InvariantCulture);
                        float c = float.Parse(parts[3], CultureInfo.InvariantCulture);
                        float d = float.Parse(parts[4], CultureInfo.InvariantCulture);
                        AnchorRX = a + c;
                        AnchorBY = b + d;
                        return;
                    }
                }
            }
            catch { }
        }

        public bool Has(string st)
        {
            return File.Exists(Path.Combine(Dir, st + ".png"));
        }

        public List<Bitmap> State(string st)
        {
            List<Bitmap> hit;
            if (Cache.TryGetValue(st, out hit)) return hit;
            List<Bitmap> list = LoadStrip(Path.Combine(Dir, st + ".png"), Cell);
            if (list.Count == 0 && st != "idle") return State("idle");
            Cache[st] = list;
            return list;
        }

        static List<Bitmap> LoadStrip(string path, int cell)
        {
            List<Bitmap> list = new List<Bitmap>();
            if (!File.Exists(path)) return list;
            Image img = null;
            try
            {
                img = Image.FromFile(path);
                int n = img.Width / cell;
                for (int i = 0; i < n; i++)
                {
                    Bitmap bmp = new Bitmap(cell, cell, PixelFormat.Format32bppArgb);
                    using (Graphics g = Graphics.FromImage(bmp))
                    {
                        g.CompositingMode = CompositingMode.SourceCopy;
                        g.InterpolationMode = InterpolationMode.NearestNeighbor;
                        g.PixelOffsetMode = PixelOffsetMode.Half;
                        g.DrawImage(img, new Rectangle(0, 0, cell, cell), i * cell, 0, cell, cell, GraphicsUnit.Pixel);
                    }
                    list.Add(bmp);
                }
            }
            catch { }
            finally { if (img != null) img.Dispose(); }
            return list;
        }
    }

    internal sealed class Overlay : Form
    {
        public Skin skin;
        public string state = "idle";
        public float scale = 1f;
        public int FrameIndex;
        public int bob;
        public int curX = int.MinValue, curY = int.MinValue;
        public int baseX = int.MinValue, baseY = int.MinValue;
        public float anchorRX = 92f;
        public float anchorBY = 110f;

        protected override bool ShowWithoutActivation { get { return true; } }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ExStyle |= 0x08080028;
                return cp;
            }
        }

        public Overlay()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.Black;
            Width = 160;
            Height = 160;
            SetStyle(ControlStyles.ResizeRedraw, true);
        }

        protected override void OnPaintBackground(PaintEventArgs e) { }
        protected override void OnPaint(PaintEventArgs e) { }

        public List<Bitmap> Frames()
        {
            if (skin == null) return new List<Bitmap>();
            return skin.State(state);
        }

        public int W()
        {
            return (int)Math.Round((float)(skin != null ? skin.Cell : 112) * scale);
        }
        public int H()
        {
            return (int)Math.Round((float)(skin != null ? skin.Cell : 112) * scale);
        }

        public void Push(int x, int y)
        {
            List<Bitmap> fs = Frames();
            if (fs.Count == 0) return;
            Image img = fs[FrameIndex % fs.Count];
            int w = (int)Math.Round(img.Width * scale);
            int h = (int)Math.Round(img.Height * scale);
            if (w < 1) w = 1;
            if (h < 1) h = 1;
            Bitmap bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
            try
            {
                using (Graphics g = Graphics.FromImage(bmp))
                {
                    g.CompositingMode = CompositingMode.SourceCopy;
                    g.InterpolationMode = InterpolationMode.NearestNeighbor;
                    g.PixelOffsetMode = PixelOffsetMode.Half;
                    g.SmoothingMode = SmoothingMode.None;
                    g.DrawImage(img, new Rectangle(0, 0, w, h));
                }
                IntPtr screen = N.GetDC(IntPtr.Zero);
                IntPtr mem = N.CreateCompatibleDC(screen);
                IntPtr hbmp = bmp.GetHbitmap(Color.FromArgb(0));
                IntPtr old = N.SelectObject(mem, hbmp);
                try
                {
                    POINT dst = new POINT();
                    dst.X = x; dst.Y = y;
                    SIZE size = new SIZE();
                    size.CX = w; size.CY = h;
                    POINT src = new POINT();
                    src.X = 0; src.Y = 0;
                    BLENDFUNCTION blend = new BLENDFUNCTION();
                    blend.Op = N.AC_SRC_OVER;
                    blend.Flags = 0;
                    blend.Alpha = 255;
                    blend.Format = N.AC_SRC_ALPHA;
                    N.UpdateLayeredWindow(Handle, screen, ref dst, ref size, mem, ref src, 0, ref blend, N.ULW_ALPHA);
                }
                finally
                {
                    N.SelectObject(mem, old);
                    N.DeleteObject(hbmp);
                    N.DeleteDC(mem);
                    N.ReleaseDC(IntPtr.Zero, screen);
                }
            }
            finally { bmp.Dispose(); }
            curX = x;
            curY = y;
        }

        public void Place(int x, int y)
        {
            baseX = x;
            baseY = y;
            if (!Visible) Visible = true;
            N.SetWindowPos(Handle, N.HWND_TOPMOST, x, y + bob, W(), H(), N.SWP_NOACTIVATE);
            Push(x, y + bob);
        }

        public bool Advance()
        {
            List<Bitmap> fs = Frames();
            if (fs.Count == 0) return false;
            FrameIndex++;
            bool wrapped = FrameIndex >= fs.Count;
            if (wrapped) FrameIndex = 0;
            if (baseX != int.MinValue) Push(baseX, baseY + bob);
            return wrapped;
        }

        public void Hide2()
        {
            if (Visible) Visible = false;
        }
    }

    internal static class Program
    {
        public const int CELL = 112;
        public const int ROTATE_GAP = 2200;
        public const int GWL_EXSTYLE = -20;
        public const int WS_EX_TOOLWINDOW = 128;
        public const int WS_EX_NOACTIVATE = 134217728;

        public const float ScaleMin = 0.75f;
        public const float ScaleMax = 3.00f;
        public static readonly int[] ScaleSteps = new int[] { 75, 100, 125, 150, 200, 250, 300 };

        public static Skin clawd, deepy, cur;
        public static Overlay ov;
        public static NotifyIcon tray;
        public static Icon icoClawd, icoDeepy;
        public static System.Windows.Forms.Timer track, anim;
        public static string baseDir, cfgPath;
        public static Dictionary<string, string> cfg = new Dictionary<string, string>();
        public static IntPtr cached = IntPtr.Zero;
        public static int lastCandTick, lastVariantTick, bobStep;
        public static bool wasVisible;
        public static List<string> rotate = new List<string>();
        public static int rotateIdx;
        public static bool playingRotate;
        public static int lastRotateTick;
        public static RECT lastRect;
        public static bool hasRect;
        public static TrackBar scaleBar;
        public static Label scalePct;
        public static ToolStripControlHost scaleHost;
        public static bool previewOnly;
        public static bool menuOpen;
        public static bool closeAfterClick;
        public static string[] clawdIdle = new string[] { "idle", "idle-wave", "idle-look" };
        public static string[] deepyIdle = new string[] { "idle" };
        public static Random rnd = new Random();
        public static string weaselRoot, weaselServer;
        public static uint myPid;
        public static string learnedCls;

        [STAThread]
        static void Main(string[] args)
        {
            try { N.SetProcessDpiAwarenessContext(N.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2); }
            catch { try { N.SetProcessDPIAware(); } catch { } }

            myPid = (uint)Process.GetCurrentProcess().Id;
            baseDir = AppDomain.CurrentDomain.BaseDirectory;
            cfgPath = Path.Combine(baseDir, "config.ini");
            LoadCfg();

            clawd = new Skin("Clawd", Path.Combine(baseDir, "clawd"), CELL, 80);
            deepy = new Skin("Deepy", Path.Combine(baseDir, "deepy"), CELL, 50);

            bool demo = args.Length > 0 && args[0] == "demo";
            bool openScale = args.Length > 0 && args[0] == "scale";
            bool openMenu = args.Length > 0 && args[0] == "menu";

            string want = (args.Length > 0 && args[0] != "demo" && args[0] != "scale" && args[0] != "menu") ? args[0] : Cfg("mascot", "clawd");
            cur = (want == "deepy" && Directory.Exists(deepy.Dir)) ? deepy : clawd;

            int dpi = 96;
            try
            {
                IntPtr dc = N.GetDC(IntPtr.Zero);
                dpi = N.GetDeviceCaps(dc, N.LOGPIXELSX);
                N.ReleaseDC(IntPtr.Zero, dc);
            }
            catch { }
            float sc = dpi >= 144 ? 0.75f : 1f;
            string s = Cfg("scale", "");
            if (s != "")
            {
                float f;
                if (float.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out f) && f > 0.3f && f < 4f) sc = f;
            }
            if (sc < ScaleMin) sc = ScaleMin;
            if (sc > ScaleMax) sc = ScaleMax;

            ov = new Overlay();
            ov.skin = cur;
            ov.anchorRX = cur.AnchorRX;
            ov.anchorBY = cur.AnchorBY;
            ov.scale = sc;
            ov.Show();
            ov.Visible = false;
            BuildRotate(cur);

            if (demo) { PickIdle(); ov.Place(360, 320); }

            BuildTray();

            track = new System.Windows.Forms.Timer();
            track.Interval = 70;
            track.Tick += new EventHandler(OnTrack);
            if (!demo && !openScale) track.Start();

            anim = new System.Windows.Forms.Timer();
            anim.Interval = cur.FrameMs;
            anim.Tick += new EventHandler(OnAnim);
            anim.Start();

            if (openScale) { track.Start(); }
            if (openMenu)
            {
                System.Windows.Forms.Timer tm = new System.Windows.Forms.Timer();
                tm.Interval = 400;
                tm.Tick += delegate
                {
                    tm.Stop();
                    ShowTrayMenu();
                };
                tm.Start();
            }

            Application.Run();
        }

        // ---------- config ----------
        public static void LoadCfg()
        {
            try
            {
                if (!File.Exists(cfgPath)) return;
                string[] lines = File.ReadAllLines(cfgPath);
                for (int i = 0; i < lines.Length; i++)
                {
                    int p = lines[i].IndexOf('=');
                    if (p > 0) cfg[lines[i].Substring(0, p).Trim()] = lines[i].Substring(p + 1).Trim();
                }
            }
            catch { }
        }

        public static void SaveCfg()
        {
            try
            {
                StringBuilder sb = new StringBuilder();
                foreach (KeyValuePair<string, string> kv in cfg) sb.AppendLine(kv.Key + "=" + kv.Value);
                File.WriteAllText(cfgPath, sb.ToString());
            }
            catch { }
        }

        public static void SaveNow() { SaveCfg(); }

        public static string Cfg(string key, string dflt)
        {
            string v;
            if (cfg.TryGetValue(key, out v)) return v;
            return dflt;
        }

        public static void DbLog(string what)
        {
            try
            {
                if (Cfg("debug", "0") != "1") return;
                File.AppendAllText(Path.Combine(baseDir, "debug.log"), DateTime.Now.ToString("HH:mm:ss.fff") + " " + what + Environment.NewLine);
            }
            catch { }
        }

        // ---------- scale ----------
        public static float CurrentScale { get { return ov != null ? ov.scale : 1f; } }

        public static void SetScale(float v)
        {
            if (v < ScaleMin) v = ScaleMin;
            if (v > ScaleMax) v = ScaleMax;
            ov.scale = v;
            cfg["scale"] = v.ToString("0.##", CultureInfo.InvariantCulture);
            SaveCfg();
            ov.Hide2();
            hasRect = false;
        }

        public static void SetScaleLive(float v)
        {
            if (v < ScaleMin) v = ScaleMin;
            if (v > ScaleMax) v = ScaleMax;
            try
            {
                if (scalePct != null) scalePct.Text = ((int)Math.Round(v * 100f)) + "%";
            }
            catch { }
            ov.scale = v;
            cfg["scale"] = v.ToString("0.##", CultureInfo.InvariantCulture);
            try
            {
                if (ov.Visible && hasRect && !previewOnly)
                {
                    Place(lastRect);
                }
                else
                {
                    PreviewBesideMenu();
                }
            }
            catch { }
        }

        static void PreviewBesideMenu()
        {
            if (tray == null || tray.ContextMenuStrip == null) return;
            Rectangle mb = tray.ContextMenuStrip.Bounds;
            if (mb.Width <= 0 || mb.Height <= 0) return;
            previewOnly = true;
            int w = ov.W(), h = ov.H();
            Rectangle wa = Screen.FromPoint(new Point(mb.Left, mb.Top)).WorkingArea;
            int x = mb.Right + 10;
            int y = mb.Top + (mb.Height - h) / 2;
            if (x + w > wa.Right) x = mb.Left - 10 - w;
            if (x < wa.Left + 2) x = wa.Left + 2;
            if (x + w > wa.Right) x = wa.Right - w;
            if (y + h > wa.Bottom) y = wa.Bottom - h;
            if (y < wa.Top + 2) y = wa.Top + 2;
            ov.Place(x, y);
        }

        static int DpiPx(int px)
        {
            float s = 1f;
            try { using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) s = g.DpiX / 96f; }
            catch { s = 1f; }
            if (s < 0.5f || s > 5f) s = 1f;
            int v = (int)Math.Round(px * s);
            return v < 1 ? 1 : v;
        }

        public static void EndPreview()
        {
            if (!previewOnly) return;
            previewOnly = false;
            ov.Hide2();
            hasRect = false;
        }

        public static void ShowTrayMenu()
        {
            if (tray == null || tray.ContextMenuStrip == null) return;
            // 右击托盘图标由 NotifyIcon.WmMouseUp 调私有 ShowContextMenu()，顺序是：
            //   1) GetCursorPos
            //   2) SetForegroundWindow(托盘窗口句柄)      ← 少了这一步，菜单关不掉、位置也会飘
            //   3) ContextMenuStrip.ShowInTaskbar(x, y)  ← 才是位置算法的真身
            // 自己拼 Show(pt, dir) 永远差一点点。双击直接反射调同一个私有方法，
            // 两条入口走的就是同一段代码，位置/焦点/关闭行为逐像素一致。
            try
            {
                MethodInfo mi = typeof(NotifyIcon).GetMethod("ShowContextMenu",
                    BindingFlags.Instance | BindingFlags.NonPublic);
                if (mi != null) { mi.Invoke(tray, null); return; }
            }
            catch (Exception ex) { DbLog("menu:reflect-fail " + ex.GetType().Name); }
            FallbackShowMenu();
        }

        // 反射拿不到时（例如未来 .NET 改了私有方法名）的兜底：照抄 ShowInTaskbar 的算法。
        static void FallbackShowMenu()
        {
            ContextMenuStrip m = tray.ContextMenuStrip;
            if (m == null) return;
            Size sz = m.GetPreferredSize(Size.Empty);
            Point pt = Cursor.Position;
            // AboveLeft：菜单右下角贴光标
            int x = pt.X - sz.Width;
            int y = pt.Y - sz.Height;
            Rectangle scr = Screen.FromPoint(new Point(x + sz.Width / 2, y + sz.Height / 2)).Bounds;
            if (y < scr.Top) { y = pt.Y; }            // 翻转成 BelowLeft
            else if (x < scr.Left) { x = pt.X; }      // 翻转成 AboveRight
            if (x < scr.Left) x = scr.Left;
            if (y < scr.Top) y = scr.Top;
            if (x + sz.Width > scr.Right) x = scr.Right - sz.Width;
            if (y + sz.Height > scr.Bottom) y = scr.Bottom - sz.Height;
            m.Show(new Point(x, y));
        }

        // ---------- placement (identical to original) ----------
        public static void Place(RECT r)
        {
            lastRect = r;
            hasRect = true;
            Rectangle wa = Screen.FromPoint(new Point((r.L + r.R) / 2, (r.T + r.B) / 2)).WorkingArea;
            int W = ov.W(), H = ov.H();
            int left = r.R + 4 - (int)Math.Round((double)(ov.anchorRX * ov.scale));
            int top = r.T + 2 - (int)Math.Round((double)(ov.anchorBY * ov.scale));
            if (top < wa.Top + 2) top = r.B - H / 3;
            if (left < wa.Left + 2) left = wa.Left + 2;
            if (left + W > wa.Right) left = wa.Right - W;
            if (top + H > wa.Bottom) top = wa.Bottom - H;
            ov.Place(left, top);
        }

        public static void Place(IntPtr hwnd)
        {
            RECT r;
            N.GetWindowRect(hwnd, out r);
            Place(r);
        }

        static void OnTrack(object sender, EventArgs e)
        {
            if (menuOpen) return;
            IntPtr h = IntPtr.Zero;
            if (cached != IntPtr.Zero && N.IsWindow(cached) && N.IsWindowVisible(cached))
            {
                RECT r;
                N.GetWindowRect(cached, out r);
                if (r.R - r.L > 40 && r.B - r.T > 18) h = cached;
                else cached = IntPtr.Zero;
            }
            if (h == IntPtr.Zero)
            {
                h = FindCandidate();
                cached = h;
            }
            int now = Environment.TickCount;
            if (h == IntPtr.Zero)
            {
                if (lastCandTick < 0) lastCandTick = now;
                if (wasVisible) { wasVisible = false; DbLog("hide"); }
                ov.Hide2();
                return;
            }
            if (!wasVisible)
            {
                wasVisible = true;
                playingRotate = false;
                if (now - lastRotateTick > 8800) lastRotateTick = now;
                PickIdle();
            }
            lastCandTick = now;
            previewOnly = false;
            Place(h);
        }

        static bool LooksLikeCandidate(IntPtr h, out string cls)
        {
            cls = null;
            if (!N.IsWindowVisible(h)) return false;
            uint pid;
            N.GetWindowThreadProcessId(h, out pid);
            if (pid == myPid) return false;
            StringBuilder sb = new StringBuilder(256);
            N.GetClassNameW(h, sb, 256);
            cls = sb.ToString();
            if (cls == null || !cls.StartsWith("ATL:")) return false;
            if ((N.GetWindowLong(h, GWL_EXSTYLE) & (WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW)) == 0) return false;
            if (N.GetWindowTextLength(h) > 0) return false;
            RECT r;
            if (!N.GetWindowRect(h, out r)) return false;
            int w = r.R - r.L;
            int hh = r.B - r.T;
            if (w < 60 || hh < 24 || w > 1600 || hh > 320) return false;
            return true;
        }

        static IntPtr FindCandidate()
        {
            IntPtr fg = N.GetForegroundWindow();
            uint fgPid = 0;
            N.GetWindowThreadProcessId(fg, out fgPid);
            IntPtr best = IntPtr.Zero, bestAny = IntPtr.Zero;
            int bestArea = 0, bestAnyArea = 0;
            string anyCls = null;
            EnumProc cb = delegate(IntPtr h, IntPtr p)
            {
                string cls;
                if (!LooksLikeCandidate(h, out cls)) return true;
                if (learnedCls != null && cls != learnedCls) return true;
                uint pid = 0;
                N.GetWindowThreadProcessId(h, out pid);
                RECT r;
                if (!N.GetWindowRect(h, out r)) return true;
                int area = (r.R - r.L) * (r.B - r.T);
                if (pid == fgPid && area > bestArea) { best = h; bestArea = area; }
                else if (area > bestAnyArea) { bestAny = h; bestAnyArea = area; anyCls = cls; }
                return true;
            };
            N.EnumWindows(cb, IntPtr.Zero);
            if (best != IntPtr.Zero) { learnedCls = null; return best; }
            if (bestAny != IntPtr.Zero) learnedCls = anyCls;
            return bestAny;
        }

        // ---------- animation ----------
        static void OnAnim(object sender, EventArgs e)
        {
            if (!ov.Visible) return;
            bool moved = ov.Advance();
            if (cur == clawd && ov.state.StartsWith("idle"))
            {
                bobStep++;
                if (bobStep >= 5) { bobStep = 0; ov.bob = ov.bob != 0 ? 0 : -1; }
            }
            else if (ov.bob != 0) { ov.bob = 0; bobStep = 0; }
            if (!moved) return;
            int now = Environment.TickCount;
            if (playingRotate)
            {
                playingRotate = false;
                lastRotateTick = now;
                ov.state = "idle";
                PickIdle();
                return;
            }
            if (ov.state.StartsWith("idle"))
            {
                if (now - lastVariantTick > 3200) PickIdle();
                if (rotate.Count > 0 && now - lastRotateTick > ROTATE_GAP) PlayNextRotate(now);
            }
        }

        static void PickIdle()
        {
            lastVariantTick = Environment.TickCount;
            if (cur != clawd)
            {
                ov.state = "idle";
                ov.FrameIndex = 0;
                DbLog("idle");
                return;
            }
            List<string> ok = new List<string>();
            for (int i = 0; i < clawdIdle.Length; i++) if (cur.Has(clawdIdle[i])) ok.Add(clawdIdle[i]);
            string pick = ok.Count == 0 ? "idle" : ok[rnd.Next(ok.Count)];
            ov.state = pick;
            ov.FrameIndex = 0;
            DbLog(pick);
        }

        static void PlayNextRotate(int now)
        {
            if (rotate.Count == 0) return;
            if (rotateIdx >= rotate.Count) rotateIdx = 0;
            string st = rotate[rotateIdx++];
            if (!cur.Has(st)) { lastRotateTick = now; return; }
            ov.state = st;
            ov.FrameIndex = 0;
            playingRotate = true;
            lastRotateTick = now;
            DbLog("ROTATE " + st + " frames=" + cur.State(st).Count);
        }

        static void BuildRotate(Skin s)
        {
            List<string> list = new List<string>();
            try
            {
                HashSet<string> skip = new HashSet<string>();
                for (int i = 0; i < clawdIdle.Length; i++) skip.Add(clawdIdle[i]);
                for (int i = 0; i < deepyIdle.Length; i++) skip.Add(deepyIdle[i]);
                string[] files = Directory.GetFiles(s.Dir, "*.png");
                for (int i = 0; i < files.Length; i++)
                {
                    string nm = Path.GetFileNameWithoutExtension(files[i]);
                    if (!skip.Contains(nm)) list.Add(nm);
                }
                list.Sort(StringComparer.Ordinal);
            }
            catch { }
            rotate = list;
            rotateIdx = 0;
            lastRotateTick = Environment.TickCount;
        }

        // ---------- tray / menu ----------
        static void BuildTray()
        {
            icoClawd = LoadIcon("tray_clawd.ico", Application.ExecutablePath);
            icoDeepy = LoadIcon("tray_deepy.ico", Application.ExecutablePath);
            tray = new NotifyIcon();
            tray.Icon = (cur == deepy ? icoDeepy : icoClawd);
            tray.Text = "Rime 吉祥物";
            tray.Visible = true;
            RebuildMenu();
            tray.DoubleClick += delegate { ShowTrayMenu(); };
            Application.ApplicationExit += delegate
            {
                try { tray.Visible = false; tray.Dispose(); } catch { }
            };
        }

        static Icon LoadIcon(string file, string fallbackExe)
        {
            try
            {
                string p = Path.Combine(baseDir, "icons");
                p = Path.Combine(p, file);
                if (File.Exists(p)) return new Icon(p, SystemInformation.SmallIconSize);
            }
            catch { }
            try { if (File.Exists(fallbackExe)) return Icon.ExtractAssociatedIcon(fallbackExe); }
            catch { }
            return SystemIcons.Application;
        }

        static void RebuildMenu()
        {
            ContextMenuStrip menu = new ContextMenuStrip();
            menu.ShowImageMargin = true;

            ToolStripMenuItem miClawd = new ToolStripMenuItem("Clawd 螃蟹");
            miClawd.Checked = (cur == clawd);
            menu.Items.Add(miClawd);

            ToolStripMenuItem miDeepy = new ToolStripMenuItem("Deepy 蓝鲸");
            miDeepy.Checked = (cur == deepy);
            menu.Items.Add(miDeepy);

            miClawd.Click += delegate
            {
                if (cur != clawd) Switch(clawd, false);
                miClawd.Checked = (cur == clawd);
                miDeepy.Checked = (cur == deepy);
                if (!ov.Visible) PreviewBesideMenu();
            };
            miDeepy.Click += delegate
            {
                if (cur != deepy) Switch(deepy, false);
                miClawd.Checked = (cur == clawd);
                miDeepy.Checked = (cur == deepy);
                if (!ov.Visible) PreviewBesideMenu();
            };

            menu.Items.Add(new ToolStripSeparator());

            ToolStripMenuItem miSize = new ToolStripMenuItem("大小（拖动调节 75% – 300%）");
            miSize.Enabled = false;
            menu.Items.Add(miSize);

            BuildSliderRow(menu);

            menu.Items.Add(new ToolStripSeparator());

            ToolStripMenuItem miWeasel = new ToolStripMenuItem("小狼毫输入法");
            ToolStripMenuItem miSetup = new ToolStripMenuItem("输入法设定…");
            miSetup.Click += delegate { closeAfterClick = true; RunWeasel("WeaselDeployer.exe", ""); };
            miWeasel.DropDownItems.Add(miSetup);
            ToolStripMenuItem miDict = new ToolStripMenuItem("用户词典管理…");
            miDict.Click += delegate { closeAfterClick = true; RunWeasel("WeaselDeployer.exe", "/dict"); };
            miWeasel.DropDownItems.Add(miDict);
            ToolStripMenuItem miSync = new ToolStripMenuItem("用户资料同步");
            miSync.Click += delegate { closeAfterClick = true; RunWeasel("WeaselDeployer.exe", "/sync"); };
            miWeasel.DropDownItems.Add(miSync);
            ToolStripMenuItem miDeploy = new ToolStripMenuItem("重新部署");
            miDeploy.Click += delegate { closeAfterClick = true; RunWeasel("WeaselDeployer.exe", "/deploy"); };
            miWeasel.DropDownItems.Add(miDeploy);
            miWeasel.DropDownItems.Add(new ToolStripSeparator());
            ToolStripMenuItem miRestart = new ToolStripMenuItem("重启小狼毫服务");
            miRestart.Click += delegate { closeAfterClick = true; RestartWeasel(); };
            miWeasel.DropDownItems.Add(miRestart);
            ToolStripMenuItem miQuit = new ToolStripMenuItem("退出小狼毫服务");
            miQuit.Click += delegate { closeAfterClick = true; RunWeasel("WeaselServer.exe", "/quit"); };
            miWeasel.DropDownItems.Add(miQuit);
            menu.Items.Add(miWeasel);

            menu.Items.Add(new ToolStripSeparator());

            ToolStripMenuItem miExit = new ToolStripMenuItem("退出吉祥物");
            miExit.Click += delegate { closeAfterClick = true; Application.Exit(); };
            menu.Items.Add(miExit);

            menu.Opened += delegate
            {
                menuOpen = true;
                closeAfterClick = false;
                if (ov != null && !ov.Visible) PreviewBesideMenu();
            };
            menu.Closing += delegate(object s, ToolStripDropDownClosingEventArgs e)
            {
                // 点菜单项默认会关菜单；这里拦下，方便连续切形象 / 拖滑条
                if (e.CloseReason == ToolStripDropDownCloseReason.ItemClicked && !closeAfterClick)
                {
                    e.Cancel = true;
                }
            };
            menu.Closed += delegate
            {
                menuOpen = false;
                previewOnly = false;
                SaveCfg();
                if (ov != null) { ov.Hide2(); hasRect = false; }
                BeginInvokeSafe(RebuildMenu);
            };
            tray.ContextMenuStrip = menu;
            tray.Text = (cur != deepy ? "小狼毫 · Clawd" : "小狼毫 · Deepy");
        }

        static void BeginInvokeSafe(MethodInvoker mi)
        {
            try
            {
                if (ov != null && ov.IsHandleCreated) ov.BeginInvoke(mi);
                else mi();
            }
            catch { }
        }

        static void BuildSliderRow(ContextMenuStrip menu)
        {
            Panel panel = new Panel();
            panel.Width = DpiPx(300);
            panel.Height = DpiPx(64);

            scalePct = new Label();
            scalePct.AutoSize = false;
            scalePct.Font = new Font("Segoe UI", 10f, FontStyle.Bold);
            scalePct.TextAlign = ContentAlignment.MiddleLeft;
            scalePct.SetBounds(DpiPx(4), DpiPx(2), DpiPx(56), DpiPx(22));
            panel.Controls.Add(scalePct);

            scaleBar = new TrackBar();
            scaleBar.Minimum = 75;
            scaleBar.Maximum = 300;
            scaleBar.TickFrequency = 25;
            scaleBar.SmallChange = 5;
            scaleBar.LargeChange = 25;
            scaleBar.SetBounds(DpiPx(0), DpiPx(20), DpiPx(292), DpiPx(42));
            int start = (int)Math.Round(CurrentScale * 100f);
            if (start < 75) start = 75;
            if (start > 300) start = 300;
            scaleBar.Value = start;
            scalePct.Text = start + "%";
            scaleBar.ValueChanged += delegate { SetScaleLive(scaleBar.Value / 100f); };
            panel.Controls.Add(scaleBar);

            ToolStripControlHost host = new ToolStripControlHost(panel);
            host.Margin = new Padding(DpiPx(2), DpiPx(0), DpiPx(2), DpiPx(2));
            host.AutoSize = false;
            host.Size = panel.Size;
            menu.Items.Add(host);
            scaleHost = host;

            panel.MouseWheel += delegate(object s, MouseEventArgs e)
            {
                int nv = scaleBar.Value + (e.Delta > 0 ? 5 : -5);
                if (nv < 75) nv = 75;
                if (nv > 300) nv = 300;
                scaleBar.Value = nv;
            };
        }

        public static void RebuildMenuPublic()
        {
            try { if (tray != null) RebuildMenu(); } catch { }
        }

        static void Switch(Skin s)
        {
            Switch(s, true);
        }

        static void Switch(Skin s, bool rebuildMenu)
        {
            if (s == null || s == cur) return;
            cur = s;
            ov.skin = s;
            ov.anchorRX = s.AnchorRX;
            ov.anchorBY = s.AnchorBY;
            ov.FrameIndex = 0;
            anim.Interval = s.FrameMs;
            cfg["mascot"] = s.Name.ToLowerInvariant();
            SaveCfg();
            tray.Icon = (s != deepy ? icoClawd : icoDeepy);
            tray.Text = (s != deepy ? "小狼毫 · Clawd" : "小狼毫 · Deepy");
            BuildRotate(s);
            PickIdle();
            if (rebuildMenu) RebuildMenu();
            ov.Hide2();
            hasRect = false;
        }

        // ---------- weasel ----------
        static void FindWeasel()
        {
            if (weaselRoot != null && weaselRoot != "") return;
            try
            {
                RegistryKey k = Registry.LocalMachine.OpenSubKey("SOFTWARE\\WOW6432Node\\Rime\\Weasel");
                if (k == null) k = Registry.LocalMachine.OpenSubKey("SOFTWARE\\Rime\\Weasel");
                if (k != null)
                {
                    object v = k.GetValue("WeaselRoot");
                    if (v == null) v = k.GetValue("InstallDir");
                    if (v != null)
                    {
                        string p = v.ToString();
                        if (p != "" && Directory.Exists(p)) weaselRoot = p;
                    }
                    k.Close();
                }
            }
            catch { }
            if (weaselRoot == null || weaselRoot == "") return;
            string sv = Path.Combine(weaselRoot, "WeaselServer.exe");
            if (File.Exists(sv)) weaselServer = sv;
        }

        static void RunWeasel(string exe, string args)
        {
            FindWeasel();
            if (weaselRoot == null || weaselRoot == "")
            {
                MessageBox.Show("没找到小狼毫安装目录，请重新安装或检查注册表。", "Rime 吉祥物");
                return;
            }
            string path = Path.Combine(weaselRoot, exe);
            if (!File.Exists(path))
            {
                MessageBox.Show("找不到 " + exe, "Rime 吉祥物");
                return;
            }
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo();
                psi.UseShellExecute = true;
                psi.WorkingDirectory = weaselRoot;
                psi.FileName = path;
                psi.Arguments = args;
                Process.Start(psi);
            }
            catch (Exception ex)
            {
                MessageBox.Show("启动失败：" + ex.Message, "Rime 吉祥物");
            }
        }

        static void RestartWeasel()
        {
            FindWeasel();
            if (weaselServer == null || weaselServer == "")
            {
                MessageBox.Show("没找到 WeaselServer.exe", "Rime 吉祥物");
                return;
            }
            RunWeasel("WeaselServer.exe", "/quit");
            for (int i = 0; i < 20; i++)
            {
                Thread.Sleep(100);
                if (Process.GetProcessesByName("WeaselServer").Length == 0) break;
                if (i == 19)
                {
                    Process[] ps = Process.GetProcessesByName("WeaselServer");
                    for (int j = 0; j < ps.Length; j++) { try { ps[j].Kill(); } catch { } }
                    Thread.Sleep(200);
                }
            }
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo();
                psi.UseShellExecute = true;
                psi.WorkingDirectory = weaselRoot;
                psi.FileName = weaselServer;
                Process.Start(psi);
            }
            catch (Exception ex)
            {
                MessageBox.Show("重启失败：" + ex.Message, "Rime 吉祥物");
            }
        }
    }
}
