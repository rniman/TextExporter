using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Windows.Forms;

namespace TextExporter
{
    public sealed class PreviewSprite
    {
        public string Id;
        public string Text;
        public int Page;
        public Rectangle Bounds;
        public double[] UV;
    }

    // Keep a single page at native resolution. Zoom, background and guides are
    // view transforms, so changing them never reloads or edits the PNG.
    public sealed class PreviewCanvas : ScrollableControl
    {
        public static readonly int[] ZoomLevels = { 5, 10, 25, 50, 75, 100, 150, 200, 300, 400, 800 };
        public int ZoomPercent { get; private set; } // 0 = fit
        public int PaddingPixels { get; private set; }
        public bool ShowUV { get; set; }
        public bool ShowPadding { get; set; }
        public bool GrayChecker { get; set; }
        public Color Matte { get; set; } // Color.Empty = checkerboard
        public PreviewSprite SelectedSprite { get; private set; }
        public bool Pinned { get; private set; }
        public event EventHandler ViewChanged;
        public event EventHandler SelectionChanged;

        private Bitmap page;
        private Bitmap original;
        private BitmapData locked;
        private PreviewSprite[] sprites = new PreviewSprite[0];
        private Point down, scrollStart;
        private bool pressed, dragged;
        private readonly TextureBrush checker;
        private readonly TextureBrush grayChecker;

        public PreviewCanvas()
        {
            DoubleBuffered = true;
            ResizeRedraw = true;
            AutoScroll = true;
            SetStyle(ControlStyles.StandardDoubleClick, true);
            TabStop = true;
            BackColor = Color.FromArgb(34, 43, 60);
            using (Bitmap tile = new Bitmap(24, 24))
            using (Graphics g = Graphics.FromImage(tile))
            {
                g.Clear(Color.White);
                g.FillRectangle(Brushes.Black, 0, 0, 12, 12);
                g.FillRectangle(Brushes.Black, 12, 12, 12, 12);
                checker = new TextureBrush(tile);
                g.Clear(Color.FromArgb(94, 104, 121));
                using (Brush shade = new SolidBrush(Color.FromArgb(71, 81, 98)))
                {
                    g.FillRectangle(shade, 0, 0, 12, 12);
                    g.FillRectangle(shade, 12, 12, 12, 12);
                }
                grayChecker = new TextureBrush(tile);
            }
        }

        public void LoadPage(string file, PreviewSprite[] items, int padding, bool premultiplied)
        {
            ReleasePage();
            original = new Bitmap(file);
            // PNG loaders assume straight alpha. Reinterpret the exported bytes
            // as PArgb for premultiplied pages to avoid multiplying alpha twice.
            if (premultiplied)
            {
                locked = original.LockBits(new Rectangle(Point.Empty, original.Size),
                    ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                page = new Bitmap(locked.Width, locked.Height, locked.Stride,
                    PixelFormat.Format32bppPArgb, locked.Scan0);
            }
            else page = original;
            sprites = items;
            PaddingPixels = padding;
            SetSelection(null, false);
            AutoScrollPosition = Point.Empty;
            UpdateExtent();
        }

        private void ReleasePage()
        {
            if (page != null && page != original) page.Dispose();
            if (locked != null) original.UnlockBits(locked);
            if (original != null) original.Dispose();
            locked = null;
            page = original = null;
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                ReleasePage();
                checker.Dispose();
                grayChecker.Dispose();
            }
            base.Dispose(disposing);
        }

        public double ViewScale
        {
            get
            {
                if (page == null) return 1;
                if (ZoomPercent > 0) return ZoomPercent / 100.0;
                return Math.Min(8.0, Math.Min(Math.Max(1, ClientSize.Width - 24) / (double)page.Width,
                    Math.Max(1, ClientSize.Height - 24) / (double)page.Height));
            }
        }

        public Rectangle ImageBounds
        {
            get
            {
                if (page == null) return Rectangle.Empty;
                double scale = ViewScale;
                int w = Math.Max(1, (int)Math.Round(page.Width * scale));
                int h = Math.Max(1, (int)Math.Round(page.Height * scale));
                return new Rectangle(Math.Max(0, (ClientSize.Width - w) / 2) + AutoScrollPosition.X,
                    Math.Max(0, (ClientSize.Height - h) / 2) + AutoScrollPosition.Y, w, h);
            }
        }

        private void UpdateExtent()
        {
            AutoScrollMinSize = ZoomPercent == 0 ? Size.Empty : ImageBounds.Size;
            Invalidate();
            if (ViewChanged != null) ViewChanged(this, EventArgs.Empty);
        }

        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            if (page != null && ViewChanged != null) ViewChanged(this, EventArgs.Empty);
        }

        public void SetZoom(int percent, Point anchor)
        {
            if (page == null || ZoomPercent == percent) return;
            Rectangle old = ImageBounds;
            double x = Math.Min(1, Math.Max(0, (anchor.X - old.X) / (double)old.Width));
            double y = Math.Min(1, Math.Max(0, (anchor.Y - old.Y) / (double)old.Height));
            ZoomPercent = percent;
            UpdateExtent();
            Rectangle next = ImageBounds;
            AutoScrollPosition = new Point(Math.Max(0, (int)Math.Round(next.Width * x - anchor.X)),
                Math.Max(0, (int)Math.Round(next.Height * y - anchor.Y)));
            if (!Pinned) SetSelection(null, false);
        }

        public void StepZoom(int direction, Point anchor)
        {
            double current = ViewScale * 100;
            for (int i = 0; i < ZoomLevels.Length; ++i)
            {
                int target = ZoomLevels[direction > 0 ? i : ZoomLevels.Length - 1 - i];
                if ((target - current) * direction > 0.001) { SetZoom(target, anchor); return; }
            }
            if (direction < 0 && current <= ZoomLevels[0] && ZoomPercent != 0 &&
                (page.Width * ViewScale > ClientSize.Width || page.Height * ViewScale > ClientSize.Height))
                SetZoom(0, anchor);
        }

        protected override void OnMouseWheel(MouseEventArgs e)
        {
            if (e.Delta != 0) StepZoom(Math.Sign(e.Delta), e.Location);
            if (e is HandledMouseEventArgs) ((HandledMouseEventArgs)e).Handled = true;
        }

        public PreviewSprite HitTest(Point point)
        {
            Rectangle view = ImageBounds;
            if (!view.Contains(point)) return null;
            int x = (int)((point.X - view.X) * (double)page.Width / view.Width);
            int y = (int)((point.Y - view.Y) * (double)page.Height / view.Height);
            foreach (PreviewSprite sprite in sprites)
                if (sprite.Bounds.Contains(x, y)) return sprite;
            return null;
        }

        private void SetSelection(PreviewSprite item, bool pin)
        {
            if (SelectedSprite == item && Pinned == pin) return;
            SelectedSprite = item;
            Pinned = pin;
            Invalidate();
            if (SelectionChanged != null) SelectionChanged(this, EventArgs.Empty);
        }

        public void Reveal(PreviewSprite item, bool fitSelection)
        {
            if (item == null) { SetSelection(null, false); return; }
            if (page == null || Array.IndexOf(sprites, item) < 0) return;
            SetSelection(item, true);
            Rectangle r = item.Bounds;
            if (fitSelection)
            {
                // Reserve room for both scroll bars and a margin around the selection.
                // Page fit still works when even 5% would crop a large sprite.
                int level = 0;
                foreach (int candidate in ZoomLevels)
                    if (r.Width * candidate <= (Width - 48) * 100 &&
                        r.Height * candidate <= (Height - 48) * 100) level = candidate;
                SetZoom(level, Point.Empty);
            }
            Rectangle image = ImageBounds;
            AutoScrollPosition = new Point(
                Math.Max(0, (int)((r.X + r.Width / 2.0) * image.Width / page.Width - ClientSize.Width / 2.0)),
                Math.Max(0, (int)((r.Y + r.Height / 2.0) * image.Height / page.Height - ClientSize.Height / 2.0)));
            Invalidate();
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button != MouseButtons.Left) return;
            Focus();
            down = e.Location;
            scrollStart = AutoScrollPosition;
            pressed = true;
            dragged = false;
            Capture = true;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e);
            if (pressed && Capture)
            {
                if (Math.Abs(e.X - down.X) + Math.Abs(e.Y - down.Y) > 3) dragged = true;
                if (dragged)
                {
                    Cursor = Cursors.SizeAll;
                    AutoScrollPosition = new Point(Math.Max(0, down.X - e.X - scrollStart.X),
                        Math.Max(0, down.Y - e.Y - scrollStart.Y));
                }
            }
            else if (!Pinned) SetSelection(HitTest(e.Location), false);
        }

        protected override void OnMouseUp(MouseEventArgs e)
        {
            base.OnMouseUp(e);
            if (!pressed || e.Button != MouseButtons.Left) return;
            pressed = Capture = false;
            Cursor = Cursors.Default;
            PreviewSprite hit = HitTest(e.Location);
            if (!dragged) SetSelection(hit, hit != null && (!Pinned || hit != SelectedSprite));
            else if (!Pinned) SetSelection(hit, false);
        }

        protected override void OnMouseLeave(EventArgs e)
        {
            if (!Pinned) SetSelection(null, false);
            base.OnMouseLeave(e);
        }

        protected override void OnScroll(ScrollEventArgs e)
        {
            base.OnScroll(e);
            if (!Pinned) SetSelection(null, false);
            Invalidate();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            if (page == null) return;
            Graphics g = e.Graphics;
            Rectangle view = ImageBounds;
            g.SetClip(view, CombineMode.Intersect);
            if (Matte.IsEmpty)
            {
                TextureBrush pattern = GrayChecker ? grayChecker : checker;
                pattern.ResetTransform();
                pattern.TranslateTransform(view.X, view.Y);
                g.FillRectangle(pattern, view);
            }
            else using (Brush bg = new SolidBrush(Matte)) g.FillRectangle(bg, view);
            g.InterpolationMode = ViewScale >= 1 ? InterpolationMode.NearestNeighbor : InterpolationMode.HighQualityBilinear;
            g.PixelOffsetMode = PixelOffsetMode.Half;
            g.DrawImage(page, view, 0, 0, page.Width, page.Height, GraphicsUnit.Pixel);
            if (!ShowUV && !ShowPadding && SelectedSprite == null) return;

            float sx = view.Width / (float)page.Width, sy = view.Height / (float)page.Height;
            g.PixelOffsetMode = PixelOffsetMode.Default;
            using (Brush amber = new SolidBrush(Color.FromArgb(135, 255, 160, 20)))
            using (Pen uv = new Pen(Color.FromArgb(0, 196, 255)))
            using (Pen active = new Pen(Color.FromArgb(255, 65, 150), 2))
            using (GraphicsPath ring = new GraphicsPath(FillMode.Alternate))
            {
                foreach (PreviewSprite sprite in sprites)
                {
                    Rectangle r = sprite.Bounds;
                    RectangleF box = new RectangleF(view.X + r.X * sx, view.Y + r.Y * sy, r.Width * sx, r.Height * sy);
                    RectangleF outer = RectangleF.Inflate(box, PaddingPixels * sx, PaddingPixels * sy);
                    if (!outer.IntersectsWith(e.ClipRectangle)) continue;
                    if (ShowPadding && PaddingPixels > 0)
                    {
                        ring.Reset();
                        ring.AddRectangle(outer);
                        ring.AddRectangle(box);
                        g.FillPath(amber, ring);
                    }
                    if (ShowUV || sprite == SelectedSprite)
                        g.DrawRectangle(sprite == SelectedSprite ? active : uv, box.X, box.Y, box.Width, box.Height);
                }
            }
        }
    }
}
