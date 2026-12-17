// Web versions of the iOS app's building blocks (ios/Wishbone/Views/Theme.swift, NameModal.swift).
import React, { CSSProperties, ReactNode, useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import {
  AlertCircle,
  CheckCircle2,
  Gift as GiftIcon,
  Info,
  LucideIcon,
  X,
  Cake,
  Heart,
  PawPrint,
  House,
  User,
} from "lucide-react";
import { Occasion } from "./logic";
import { store, useStore } from "./store";

export const C = {
  bg: "#FAF7F2",
  sunken: "#F1ECE6",
  border: "#ECE6DF",
  edge: "#E2DAD1",
  text: "#2B2233",
  muted: "#6E6474",
  outline: "#4F4555",
  primary: "#E2335F",
  primaryInk: "#C2264F",
  blue: "#2374C8",
  blueEdge: "#164F8A",
  success: "#128A5E",
  danger: "#B3203F",
  pinkTint: "#FDE4EA",
  pinkInk: "#C2264F",
  mintTint: "#DDF3EA",
  mintInk: "#157553",
  skyTint: "#E3F0FD",
  skyInk: "#1F6FB8",
  sunTint: "#FFF1CC",
  sunInk: "#8A5A00",
  grapeTint: "#EFE7FB",
  grapeInk: "#6A3FB5",
  sandTint: "#F1ECE6",
  sandInk: "#4F4555",
};

export const OCCASION_STYLE: Record<Occasion, { icon: LucideIcon; tint: string; ink: string }> = {
  birthday: { icon: Cake, tint: C.pinkTint, ink: C.pinkInk },
  general: { icon: GiftIcon, tint: C.pinkTint, ink: C.pinkInk },
  holidays: { icon: GiftIcon, tint: C.mintTint, ink: C.mintInk },
  wedding: { icon: Heart, tint: C.grapeTint, ink: C.grapeInk },
  pets: { icon: PawPrint, tint: C.skyTint, ink: C.skyInk },
  home: { icon: House, tint: C.sunTint, ink: C.sunInk },
  me: { icon: User, tint: C.sandTint, ink: C.sandInk },
};

type Variant = "primary" | "white" | "green" | "blue";

interface ChunkyProps extends React.ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: Variant;
  full?: boolean;
  height?: number;
  radius?: number;
  depth?: number;
  face?: string;
  edge?: string;
  fg?: string;
}

/** A chunky, pressable button: a coloured face sitting on a darker edge that sinks when pressed. */
export const Chunky = React.forwardRef<HTMLButtonElement, ChunkyProps>(function Chunky(
  { variant = "primary", full = true, height, radius, depth, face, edge, fg, className = "", style, ...rest },
  ref,
) {
  const vars: Record<string, string> = {};
  if (height) vars["--h"] = `${height}px`;
  if (radius) vars["--r"] = `${radius}px`;
  if (depth != null) vars["--depth"] = `${depth}px`;
  if (face) vars["--face"] = face;
  if (edge) vars["--edge-c"] = edge;
  if (fg) vars["--fg"] = fg;
  const cls = ["chunky", variant !== "primary" && variant, variant === "white" && "stroke", full && "full", className]
    .filter(Boolean)
    .join(" ");
  return <button ref={ref} type="button" className={cls} style={{ ...(vars as CSSProperties), ...style }} {...rest} />;
});

export function IconBadge({ icon: Icon, tint, ink, size = 48 }: { icon: LucideIcon; tint: string; ink: string; size?: number }) {
  return (
    <span
      aria-hidden
      className="icon-badge"
      style={{ width: size, height: size, borderRadius: size * 0.33, background: tint, color: ink }}
    >
      <Icon size={Math.round(size * 0.45)} strokeWidth={2.4} />
    </span>
  );
}

export function OccasionBadge({ occasion, size = 48 }: { occasion: Occasion; size?: number }) {
  const s = OCCASION_STYLE[occasion];
  return <IconBadge icon={s.icon} tint={s.tint} ink={s.ink} size={size} />;
}

export function CloseButton({ onClick, label = "Close" }: { onClick: () => void; label?: string }) {
  return (
    <button className="close-btn" onClick={onClick} aria-label={label}>
      <span>
        <X size={17} strokeWidth={3.2} color={C.text} />
      </span>
    </button>
  );
}

/** A round 44pt icon button on a white chunky tile (settings, back). */
export function IconTile({
  icon: Icon,
  label,
  onClick,
  size = 44,
  tint = "#fff",
  ink = C.text,
  edge = C.edge,
}: {
  icon: LucideIcon;
  label: string;
  onClick: () => void;
  size?: number;
  tint?: string;
  ink?: string;
  edge?: string;
}) {
  return (
    <Chunky
      full={false}
      height={size - 4}
      radius={14}
      depth={4}
      face={tint}
      edge={edge}
      fg={ink}
      aria-label={label}
      title={label}
      onClick={onClick}
      style={{ width: size - 2, padding: 0, boxShadow: `inset 0 0 0 2px ${tint === "#fff" ? C.border : edge + "99"}, 0 4px 0 ${edge}` }}
    >
      <Icon size={19} strokeWidth={2.5} />
    </Chunky>
  );
}

export function Tag({ text, icon: Icon, fill = C.sunken, ink = C.outline }: { text: string; icon?: LucideIcon; fill?: string; ink?: string }) {
  return (
    <span className="tag" style={{ background: fill, color: ink }}>
      {Icon && <Icon size={12} strokeWidth={3} />}
      <span className="clamp-1">{text}</span>
    </span>
  );
}

export function Spinner({ color }: { color?: string }) {
  return <span className="spinner" style={{ color }} role="progressbar" aria-label="Loading" />;
}

/** A product photo, or a gift icon when there's none (or it fails to load). */
export function ProductImage({ src, tint = C.sunken, style, className }: { src?: string | null; tint?: string; style?: CSSProperties; className?: string }) {
  const [state, setState] = useState<"loading" | "ok" | "failed">(src ? "loading" : "failed");
  useEffect(() => setState(src ? "loading" : "failed"), [src]);
  return (
    <div className={className} style={{ position: "relative", background: tint, overflow: "hidden", ...style }}>
      {src && state !== "failed" && (
        <img
          src={src}
          alt=""
          loading="lazy"
          referrerPolicy="no-referrer"
          onLoad={() => setState("ok")}
          onError={() => setState("failed")}
          style={{
            position: "absolute",
            inset: 0,
            width: "100%",
            height: "100%",
            objectFit: "cover",
            opacity: state === "ok" ? 1 : 0,
            transition: "opacity .25s",
          }}
        />
      )}
      {state !== "ok" && (
        <div style={{ position: "absolute", inset: 0, display: "flex", alignItems: "center", justifyContent: "center", color: C.muted }}>
          {state === "loading" ? <Spinner /> : <GiftIcon size={30} strokeWidth={2} aria-hidden />}
        </div>
      )}
    </div>
  );
}

// MARK: - Sheets

function useEscape(onClose: () => void, active = true) {
  const ref = useRef(onClose);
  ref.current = onClose;
  useEffect(() => {
    if (!active) return;
    const h = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        e.stopPropagation();
        ref.current();
      }
    };
    window.addEventListener("keydown", h);
    return () => window.removeEventListener("keydown", h);
  }, [active]);
}

let openLayers = 0;
function useBodyLock() {
  useLayoutEffect(() => {
    openLayers++;
    document.body.style.overflow = "hidden";
    return () => {
      openLayers--;
      if (openLayers <= 0) document.body.style.overflow = "";
    };
  }, []);
}

/** A sheet like the app's `.sheet` with `.large` detents. Escape or a tap outside closes it. */
export function Sheet({
  onClose,
  children,
  label,
  paper = false,
  footer,
}: {
  onClose: () => void;
  children: ReactNode;
  label: string;
  paper?: boolean;
  footer?: ReactNode;
}) {
  useBodyLock();
  useEscape(onClose);
  const panel = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const prev = document.activeElement as HTMLElement | null;
    const first = panel.current?.querySelector<HTMLElement>("[autofocus], input, textarea");
    (first ?? panel.current)?.focus({ preventScroll: true });
    return () => prev?.focus?.({ preventScroll: true });
  }, []);
  return createPortal(
    <div className="wb sheet-scrim" style={{ minHeight: 0, background: undefined }} onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div ref={panel} className={`sheet${paper ? " paper" : ""}`} role="dialog" aria-modal="true" aria-label={label} tabIndex={-1}>
        <div className="sheet-handle" aria-hidden />
        <div className="sheet-body">{children}</div>
        {footer}
      </div>
    </div>,
    document.body,
  );
}

export function SheetHeader({ title, subtitle, onClose }: { title: string; subtitle?: ReactNode; onClose: () => void }) {
  return (
    <div style={{ display: "flex", alignItems: "flex-start", gap: 8 }}>
      <div style={{ flex: 1, minWidth: 0 }}>
        <h2 className="t-title2" style={{ margin: 0 }}>
          {title}
        </h2>
        {subtitle && (
          <p className="t-sub c-muted" style={{ margin: "2px 0 0", fontWeight: 700 }}>
            {subtitle}
          </p>
        )}
      </div>
      <CloseButton onClick={onClose} />
    </div>
  );
}

/** "Delete this?" with a red button and Cancel, like iOS's confirmation dialog. */
export function ConfirmSheet({
  title,
  message,
  actions,
  onCancel,
}: {
  title: string;
  message?: string;
  actions: { label: string; destructive?: boolean; onClick: () => void }[];
  onCancel: () => void;
}) {
  useBodyLock();
  useEscape(onCancel);
  const firstBtn = useRef<HTMLButtonElement>(null);
  useEffect(() => firstBtn.current?.focus(), []);
  return createPortal(
    <div className="wb action-sheet" style={{ minHeight: 0, background: undefined }} onMouseDown={(e) => e.target === e.currentTarget && onCancel()}>
      <div role="alertdialog" aria-modal="true" aria-label={title}>
        <div style={{ background: "#fff", borderRadius: 18, overflow: "hidden", textAlign: "center" }}>
          <div style={{ padding: "16px 20px 14px" }}>
            <div className="t-foot" style={{ fontWeight: 800, color: C.muted }}>
              {title}
            </div>
            {message && (
              <div className="t-foot" style={{ fontWeight: 600, color: C.muted, marginTop: 4 }}>
                {message}
              </div>
            )}
          </div>
          {actions.map((a, i) => (
            <button
              key={a.label}
              ref={i === 0 ? firstBtn : undefined}
              onClick={a.onClick}
              style={{
                width: "100%",
                minHeight: 56,
                borderTop: `1px solid ${C.border}`,
                fontSize: 19,
                fontWeight: 700,
                color: a.destructive ? C.danger : C.blue,
              }}
            >
              {a.label}
            </button>
          ))}
        </div>
        <button
          onClick={onCancel}
          style={{ width: "100%", minHeight: 56, marginTop: 8, background: "#fff", borderRadius: 18, fontSize: 19, fontWeight: 800, color: C.blue }}
        >
          Cancel
        </button>
      </div>
    </div>,
    document.body,
  );
}

/** A Wishbone-styled pop-up asking for a name or a note (NameModal.swift). */
export function NameModal({
  title,
  icon: Icon,
  placeholder,
  confirmTitle = "Save",
  initial = "",
  fieldLabel = "List name",
  multiline = false,
  allowEmpty = false,
  footnote,
  badgeTint = C.pinkTint,
  badgeInk = C.primaryInk,
  onSave,
  onClose,
}: {
  title: string;
  icon: LucideIcon;
  placeholder: string;
  confirmTitle?: string;
  initial?: string;
  fieldLabel?: string;
  multiline?: boolean;
  allowEmpty?: boolean;
  footnote?: string;
  badgeTint?: string;
  badgeInk?: string;
  onSave: (text: string) => void;
  onClose: () => void;
}) {
  useBodyLock();
  useEscape(onClose);
  const [text, setText] = useState(initial);
  const input = useRef<HTMLInputElement & HTMLTextAreaElement>(null);
  useEffect(() => {
    input.current?.focus();
    input.current?.select?.();
  }, []);
  const trimmed = text.trim();
  const save = () => {
    if (!trimmed && !allowEmpty) return;
    onClose();
    onSave(trimmed);
  };
  const fieldStyle: CSSProperties = {
    flex: 1,
    minWidth: 0,
    border: 0,
    outline: 0,
    background: "transparent",
    fontSize: multiline ? 17 : 20,
    fontWeight: 800,
    resize: "none",
    padding: multiline ? "12px 0" : 0,
  };
  return createPortal(
    <div className="wb pop-scrim" style={{ minHeight: 0, background: undefined }} onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div className="pop-card" role="dialog" aria-modal="true" aria-label={title}>
        <div style={{ display: "flex", alignItems: "center", gap: 12, marginBottom: 16 }}>
          <span className="icon-badge" style={{ width: 44, height: 44, borderRadius: 14, background: badgeTint, color: badgeInk }} aria-hidden>
            <Icon size={20} strokeWidth={2.6} />
          </span>
          <h2 className="t-title2" style={{ margin: 0 }}>
            {title}
          </h2>
        </div>
        <label className="t-foot c-muted" style={{ fontWeight: 900, display: "block", marginBottom: 6 }}>
          {fieldLabel}
        </label>
        <div
          className="field"
          style={{ background: C.bg, borderColor: undefined, borderRadius: 16, minHeight: 54, paddingRight: 2, alignItems: multiline ? "flex-start" : "center" }}
        >
          {multiline ? (
            <textarea ref={input} rows={3} value={text} placeholder={placeholder} onChange={(e) => setText(e.target.value)} style={fieldStyle} aria-label={fieldLabel} />
          ) : (
            <input
              ref={input}
              value={text}
              placeholder={placeholder}
              onChange={(e) => setText(e.target.value)}
              onKeyDown={(e) => e.key === "Enter" && save()}
              enterKeyHint="done"
              style={fieldStyle}
              aria-label={fieldLabel}
            />
          )}
          {text && (
            <button aria-label="Clear" onClick={() => (setText(""), input.current?.focus())} style={{ width: 44, height: 44, display: "flex", alignItems: "center", justifyContent: "center" }}>
              <span style={{ width: 20, height: 20, borderRadius: 10, background: "#C9C1CC", display: "flex", alignItems: "center", justifyContent: "center" }}>
                <X size={12} strokeWidth={3.5} color="#fff" />
              </span>
            </button>
          )}
        </div>
        {footnote && (
          <p className="t-foot c-muted" style={{ margin: "10px 0 0" }}>
            {footnote}
          </p>
        )}
        <div style={{ display: "flex", gap: 10, marginTop: 16 }}>
          <Chunky variant="white" height={52} radius={16} edge={C.border} onClick={onClose}>
            Cancel
          </Chunky>
          <Chunky height={52} radius={16} disabled={!trimmed && !allowEmpty} onClick={save}>
            {confirmTitle}
          </Chunky>
        </div>
      </div>
    </div>,
    document.body,
  );
}

/** A small popover menu, anchored to its button (the list's "…" menu). */
export function Menu({ trigger, children, label }: { trigger: ReactNode; children: (close: () => void) => ReactNode; label: string }) {
  const [open, setOpen] = useState(false);
  const wrap = useRef<HTMLDivElement>(null);
  useEscape(() => setOpen(false), open);
  useEffect(() => {
    if (!open) return;
    const h = (e: MouseEvent) => !wrap.current?.contains(e.target as Node) && setOpen(false);
    document.addEventListener("mousedown", h);
    return () => document.removeEventListener("mousedown", h);
  }, [open]);
  return (
    <div ref={wrap} style={{ position: "relative" }}>
      <button aria-label={label} aria-haspopup="menu" aria-expanded={open} onClick={() => setOpen((o) => !o)}>
        {trigger}
      </button>
      {open && (
        <div className="menu" role="menu" style={{ right: 0, top: 48 }}>
          {children(() => setOpen(false))}
        </div>
      )}
    </div>
  );
}

// MARK: - Toasts

export function ToastOverlay() {
  const toast = useStore((s) => s.toast);
  useEffect(() => {
    if (!toast) return;
    const t = setTimeout(() => store.clearToast(toast.id), 2400);
    return () => clearTimeout(t);
  }, [toast]);
  if (!toast) return null;
  const Icon = toast.kind === "success" ? CheckCircle2 : toast.kind === "error" ? AlertCircle : Info;
  const color = toast.kind === "success" ? C.success : toast.kind === "error" ? C.danger : C.blue;
  return createPortal(
    <div className="wb toast-wrap" style={{ minHeight: 0, background: "none" }} aria-live="polite">
      <div key={toast.id} className="toast" role="status" onClick={() => store.clearToast()}>
        <Icon size={22} strokeWidth={2.6} color="#fff" fill={color} style={{ flex: "none" }} />
        <span>{toast.text}</span>
      </div>
    </div>,
    document.body,
  );
}

/** Copies text, falling back for older browsers. */
export async function copyText(text: string): Promise<boolean> {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    const ta = document.createElement("textarea");
    ta.value = text;
    ta.style.position = "fixed";
    ta.style.opacity = "0";
    document.body.appendChild(ta);
    ta.select();
    const ok = document.execCommand("copy");
    ta.remove();
    return ok;
  }
}

/** Everything on the clipboard (asks the browser for permission). Null when it can't be read. */
export async function readClipboard(): Promise<string | null> {
  try {
    return await navigator.clipboard.readText();
  } catch {
    return null;
  }
}

/** Opens a product page in a new tab (the app opens it in an in-app browser). */
export function openExternal(url: string | null) {
  if (url) window.open(url, "_blank", "noopener,noreferrer");
}
