// Web versions of ProductCard.swift, PhotoPickerSheet.swift, BatchImportSheet.swift and Reminders.swift.
import { useEffect, useMemo, useRef, useState } from "react";
import {
  AlertCircle,
  Bell,
  Calendar,
  Check,
  CheckCircle2,
  ClipboardPaste,
  Gift as GiftIcon,
  Image as ImageIcon,
  Info,
  Lightbulb,
  Pencil,
  Quote,
  RotateCw,
  Share,
  ShoppingCart,
  Trash2,
  Undo2,
  WifiOff,
  ImageOff,
  X,
  LucideIcon,
} from "lucide-react";
import { PhotoChoice, api, errorMessage } from "./api";
import { BatchImport, ImportRow, WishItem, WishLogic, displayBrand, displayTitle, openURL } from "./logic";
import { store, useStore } from "./store";
import { C, Chunky, CloseButton, ConfirmSheet, IconBadge, ProductImage, Sheet, SheetHeader, Spinner, Tag, copyText, readClipboard } from "./ui";

// MARK: - Card

export function ProductCard({ item, showsClaims, onTap }: { item: WishItem; showsClaims: boolean; onTap: () => void }) {
  const claimed = showsClaims && item.claimed;
  const price = WishLogic.formatPrice(item.price);
  const label = [displayTitle(item), displayBrand(item), price, claimed && "claimed"].filter(Boolean).join(", ");
  return (
    <button className="wb-card press pop-in" onClick={onTap} aria-label={label} title="Show details and actions" style={{ display: "flex", flexDirection: "column", padding: 6, gap: 8, height: "100%" }}>
      <div style={{ position: "relative", width: "100%" }}>
        <ProductImage src={item.image_url} style={{ width: "100%", aspectRatio: "4 / 5", borderRadius: 15, opacity: claimed ? 0.6 : 1 }} />
        <div style={{ position: "absolute", top: 8, left: 8, right: 8, display: "flex" }}>
          {claimed ? (
            <Tag text={item.claimed_by ? `Claimed by ${item.claimed_by}` : "Claimed"} icon={Check} fill={C.success} ink="#fff" />
          ) : item.status === "partial" ? (
            <Tag text="Needs details" icon={Pencil} fill={C.sunTint} ink={C.sunInk} />
          ) : null}
        </div>
      </div>
      <div style={{ padding: "0 6px 6px", display: "flex", flexDirection: "column", gap: 3, width: "100%" }}>
        <span className="t-foot c-muted clamp-1" style={{ fontWeight: 800 }}>
          {displayBrand(item)}
        </span>
        <span className="t-sub clamp-2">{displayTitle(item)}</span>
        {price && (
          <span className="t-headline c-primary" style={{ fontWeight: 900, marginTop: 1 }}>
            {price}
          </span>
        )}
      </div>
    </button>
  );
}

export function AddingCard() {
  return (
    <div className="wb-card" aria-label="Adding a gift" role="status" style={{ display: "flex", flexDirection: "column" }}>
      <div style={{ margin: 8, aspectRatio: "4 / 5", borderRadius: 14, background: C.sunken, display: "flex", alignItems: "center", justifyContent: "center" }}>
        <GiftIcon className="pulse" size={30} strokeWidth={2.6} color={C.primary} fill={C.primary} style={{ opacity: 0.55 }} />
      </div>
      <div style={{ padding: "0 12px 12px", display: "flex", flexDirection: "column", gap: 6 }}>
        <div style={{ width: 60, height: 10, borderRadius: 4, background: C.border }} />
        <div style={{ height: 12, borderRadius: 4, background: C.border }} />
        <span className="t-foot c-muted">Finding details…</span>
      </div>
    </div>
  );
}

// MARK: - Detail

export function ItemDetailSheet({
  listID,
  itemID,
  onClose,
  onClaim,
  onEdit,
}: {
  listID: string;
  itemID: string;
  onClose: () => void;
  onClaim: (item: WishItem) => void;
  onEdit: (item: WishItem) => void;
}) {
  const list = useStore((s) => s.lists.find((l) => l.id === listID));
  const item = list?.items.find((i) => i.id === itemID);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [photo, setPhoto] = useState(false);
  const [remind, setRemind] = useState(false);

  if (!list || !item) {
    return (
      <Sheet label="Gift" onClose={onClose}>
        <div style={{ padding: 24, display: "flex", flexDirection: "column", gap: 12, alignItems: "center" }}>
          <span className="t-headline">This gift was removed.</span>
          <Chunky variant="white" onClick={onClose}>
            Close
          </Chunky>
        </div>
      </Sheet>
    );
  }
  const shows = !(list.surpriseMode && (!list.share || !!list.share.ownerToken));
  const shared = !!list.share;
  const price = WishLogic.formatPrice(item.price);
  const meta = [displayBrand(item), WishLogic.host(item.url)].filter((v, i, a) => a.findIndex((x) => x.toLowerCase() === v.toLowerCase()) === i).join(" · ");
  const link = openURL(item);

  const refresh = async () => {
    try {
      const found = await store.refreshItem(item.id, listID);
      store.show(found ? "Details updated" : "The store didn't share more details. You can edit them.", found ? "success" : "info");
    } catch (e) {
      store.showError(e);
    }
  };
  const remove = async () => {
    setConfirmDelete(false);
    onClose();
    try {
      await store.deleteItem(item.id, listID);
      store.show("Removed", "success");
    } catch (e) {
      store.showError(e);
    }
  };
  const shareLink = async () => {
    if (!link) return;
    if (navigator.share) {
      try {
        await navigator.share({ url: link, title: displayTitle(item) });
        return;
      } catch (e) {
        if ((e as Error)?.name === "AbortError") return;
      }
    }
    await copyText(link);
    store.show("Link copied", "success");
  };

  const action = (title: string, Icon: LucideIcon, tint: string, ink: string, run: () => void) => (
    <button className="press" onClick={run} style={{ flex: 1, minHeight: 88, display: "flex", flexDirection: "column", alignItems: "center", gap: 8 }}>
      <IconBadge icon={Icon} tint={tint} ink={ink} size={56} />
      <span className="t-sub clamp-1">{title}</span>
    </button>
  );

  return (
    <Sheet label={displayTitle(item)} onClose={onClose}>
      <div style={{ padding: "12px 20px 24px", display: "flex", flexDirection: "column", gap: 16 }}>
        <div style={{ display: "flex", justifyContent: "flex-end", marginBottom: -12 }}>
          <CloseButton onClick={onClose} />
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
          <button className="press" onClick={() => setPhoto(true)} aria-label="Change photo" title="Pick a photo that matches the colour you want" style={{ position: "relative", flex: "none" }}>
            <ProductImage src={item.image_url} style={{ width: 120, height: 150, borderRadius: 18 }} />
            <span
              className="t-caption"
              style={{
                position: "absolute",
                bottom: 8,
                left: "50%",
                transform: "translateX(-50%)",
                background: "rgba(255,255,255,.94)",
                border: `1.5px solid ${C.border}`,
                borderRadius: 999,
                minHeight: 30,
                padding: "0 10px",
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                fontWeight: 900,
                whiteSpace: "nowrap",
              }}
            >
              <ImageIcon size={13} strokeWidth={2.8} /> Change
            </span>
          </button>
          <div style={{ minWidth: 0, display: "flex", flexDirection: "column", gap: 6 }}>
            <span className="t-sub c-muted clamp-1">{meta}</span>
            <h2 className="t-title3" style={{ margin: 0 }}>
              {displayTitle(item)}
            </h2>
            {price && <span className="t-title2 c-primary">{price}</span>}
          </div>
        </div>

        {item.note && (
          <div className="t-sub" style={{ display: "flex", gap: 8, padding: 12, borderRadius: 14, background: C.sunken, color: C.outline, fontWeight: 600 }}>
            <Quote size={16} style={{ flex: "none", marginTop: 2 }} /> {item.note}
          </div>
        )}
        {item.status === "partial" && (
          <div className="t-sub" style={{ display: "flex", gap: 8, padding: 12, borderRadius: 14, background: C.sunTint, color: C.sunInk, fontWeight: 600 }}>
            <Info size={18} style={{ flex: "none", marginTop: 1 }} /> The store didn't share all the details. Tap Edit to fill them in, or Refresh to try again.
          </div>
        )}

        <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
          <Chunky disabled={!link} onClick={() => link && window.open(link, "_blank", "noopener,noreferrer")}>
            <ShoppingCart size={20} strokeWidth={2.6} /> View in store
          </Chunky>
          {shows && (
            <>
              {item.claimed ? (
                <Chunky variant="white" onClick={() => onClaim(item)}>
                  <Undo2 size={20} strokeWidth={2.6} /> {item.claimed_by ? `Claimed by ${item.claimed_by} · Undo` : "Claimed · Undo"}
                </Chunky>
              ) : (
                <Chunky variant="green" onClick={() => onClaim(item)}>
                  <Check size={20} strokeWidth={3} /> I'm buying it
                </Chunky>
              )}
              <p className="t-sub c-muted" style={{ textAlign: "center", margin: 0, fontWeight: 600 }}>
                {shared ? "Claiming tells everyone with the list it's taken." : "Mark it once it's bought, so you can keep track."}
              </p>
            </>
          )}
        </div>

        <div style={{ display: "flex", gap: 8, paddingTop: 4 }}>
          {action("Edit", Pencil, C.sunTint, C.sunInk, () => onEdit(item))}
          {action("Refresh", RotateCw, C.skyTint, C.skyInk, refresh)}
          {action("Remind", Bell, C.grapeTint, C.grapeInk, () => setRemind(true))}
          {link && action("Share", Share, C.mintTint, C.mintInk, shareLink)}
        </div>

        <button
          className="press t-body"
          onClick={() => setConfirmDelete(true)}
          style={{ marginTop: 8, minHeight: 50, borderRadius: 16, border: `2px solid ${C.pinkTint}`, color: C.danger, fontWeight: 900, display: "flex", alignItems: "center", justifyContent: "center", gap: 8 }}
        >
          <Trash2 size={18} strokeWidth={2.6} /> Remove from list
        </button>
      </div>
      {confirmDelete && <ConfirmSheet title="Remove this gift?" actions={[{ label: "Remove", destructive: true, onClick: remove }]} onCancel={() => setConfirmDelete(false)} />}
      {photo && <PhotoPickerSheet listID={listID} item={item} onClose={() => setPhoto(false)} />}
      {remind && <ReminderSheet item={item} listName={list.name} onClose={() => setRemind(false)} />}
    </Sheet>
  );
}

// MARK: - Edit

export function EditItemSheet({ item, onClose, onSave }: { item: WishItem; onClose: () => void; onSave: (item: WishItem) => void }) {
  const [title, setTitle] = useState(item.title ?? "");
  const [brand, setBrand] = useState(item.brand ?? "");
  const [price, setPrice] = useState(item.price != null ? item.price.toFixed(2) : "");
  const [note, setNote] = useState(item.note ?? "");
  const clean = (s: string) => s.trim() || null;
  const save = () => {
    onSave({ ...item, title: clean(title), brand: clean(brand), price: WishLogic.parsePrice(price), note: clean(note) });
    onClose();
  };
  const group = (header: string, children: React.ReactNode) => (
    <section style={{ marginBottom: 24 }}>
      <h3 className="t-foot" style={{ margin: "0 16px 6px", color: C.muted, fontWeight: 600, textTransform: "uppercase" }}>
        {header}
      </h3>
      <div style={{ background: "#fff", borderRadius: 12, overflow: "hidden" }}>{children}</div>
    </section>
  );
  const input = { width: "100%", border: 0, outline: 0, fontSize: 17, fontWeight: 500, padding: "12px 16px", background: "transparent", resize: "none" } as const;
  return (
    <Sheet label="Edit Item" onClose={onClose} paper>
      <div style={{ position: "sticky", top: 0, background: C.bg, display: "flex", alignItems: "center", justifyContent: "space-between", minHeight: 52, padding: "0 16px", zIndex: 1 }}>
        <button onClick={onClose} style={{ color: C.primary, fontSize: 17, minHeight: 44 }}>
          Cancel
        </button>
        <span style={{ fontSize: 17, fontWeight: 700 }}>Edit Item</span>
        <button onClick={save} style={{ color: C.primary, fontSize: 17, fontWeight: 700, minHeight: 44 }}>
          Save
        </button>
      </div>
      <div style={{ padding: "12px 16px 24px" }}>
        {group(
          "Product",
          <>
            <textarea aria-label="Product name" placeholder="Product name" rows={2} value={title} onChange={(e) => setTitle(e.target.value)} style={{ ...input, borderBottom: `1px solid ${C.border}` }} />
            <input aria-label="Brand" placeholder="Brand" value={brand} onChange={(e) => setBrand(e.target.value)} style={{ ...input, borderBottom: `1px solid ${C.border}` }} />
            <div style={{ display: "flex", alignItems: "center", paddingLeft: 16 }}>
              <span style={{ color: C.muted, fontSize: 17 }}>$</span>
              <input aria-label="Price" placeholder="Price" inputMode="decimal" value={price} onChange={(e) => setPrice(e.target.value)} style={{ ...input, paddingLeft: 6 }} />
            </div>
          </>,
        )}
        {group("Note", <textarea aria-label="Note" placeholder="Size, color, or anything else" rows={3} value={note} onChange={(e) => setNote(e.target.value)} style={input} />)}
        {group(
          "Link",
          <div style={{ padding: "12px 16px", fontSize: 13, color: C.muted, wordBreak: "break-all", userSelect: "all" }}>{item.url}</div>,
        )}
      </div>
    </Sheet>
  );
}

// MARK: - Change photo

export function PhotoPickerSheet({ listID, item, onClose }: { listID: string; item: WishItem; onClose: () => void }) {
  const [phase, setPhase] = useState<{ kind: "loading" } | { kind: "loaded"; photos: PhotoChoice[] } | { kind: "failed"; message: string }>({ kind: "loading" });
  const [picked, setPicked] = useState<string | null>(null);
  const [broken, setBroken] = useState<Set<string>>(new Set());
  const [saving, setSaving] = useState(false);

  const load = async () => {
    setPhase({ kind: "loading" });
    try {
      const all = [...(await api.photos(item.url, item.title)).photos];
      if (item.image_url && !all.some((p) => p.url === item.image_url)) all.unshift({ url: item.image_url, source: null });
      setPhase({ kind: "loaded", photos: all });
    } catch (e) {
      setPhase({ kind: "failed", message: errorMessage(e) });
    }
  };
  useEffect(() => {
    load();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const save = async (url: string | null) => {
    setSaving(true);
    try {
      await store.setPhoto(url, item.id, listID);
      store.show(url == null ? "Photo removed" : "Photo updated", "success");
      onClose();
    } catch (e) {
      store.showError(e);
    }
    setSaving(false);
  };

  const brand = displayBrand(item);
  const empty = (Icon: LucideIcon, title: string, text: string, retry: boolean) => (
    <div style={{ minHeight: 260, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 12, textAlign: "center", padding: "0 12px" }}>
      <IconBadge icon={Icon} tint={C.skyTint} ink={C.skyInk} size={64} />
      <span className="t-headline" style={{ fontWeight: 900 }}>
        {title}
      </span>
      <span className="t-sub c-muted" style={{ fontWeight: 600 }}>
        {text}
      </span>
      {retry && (
        <Chunky variant="white" style={{ maxWidth: 220 }} onClick={load}>
          Try again
        </Chunky>
      )}
    </div>
  );
  const photos = phase.kind === "loaded" ? phase.photos.filter((p) => !broken.has(p.url)) : [];

  return (
    <Sheet
      label="Change photo"
      onClose={onClose}
      paper
      footer={
        <div style={{ padding: "12px 20px 8px", paddingBottom: "max(8px, env(safe-area-inset-bottom))", borderTop: `2px solid ${C.border}`, background: C.bg, display: "flex", flexDirection: "column", gap: 8 }}>
          <Chunky disabled={!picked || picked === item.image_url || saving} onClick={() => save(picked)}>
            {saving ? (
              <Spinner />
            ) : (
              <>
                <ImageIcon size={20} strokeWidth={2.6} /> Use this photo
              </>
            )}
          </Chunky>
          {item.image_url && (
            <button className="t-body c-muted" disabled={saving} onClick={() => save(null)} style={{ minHeight: 44, fontWeight: 900 }}>
              Use the gift icon instead
            </button>
          )}
        </div>
      }
    >
      <div style={{ padding: "20px 20px 16px", display: "flex", flexDirection: "column", gap: 16 }}>
        <SheetHeader title="Change photo" subtitle={`Pick the one in your colour. Photos from ${brand === "Unknown" ? "the store" : brand} come first.`} onClose={onClose} />
        {phase.kind === "loading" && (
          <div style={{ minHeight: 260, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 12, color: C.primary }}>
            <Spinner />
            <span className="t-body c-muted" style={{ fontWeight: 900 }}>
              Finding photos…
            </span>
          </div>
        )}
        {phase.kind === "failed" && empty(WifiOff, "Couldn't load photos", phase.message, true)}
        {phase.kind === "loaded" && photos.length === 0 && empty(ImageOff, "No photos found", "The store didn't share any photos of this one. You can keep the gift icon instead.", false)}
        {photos.length > 0 && (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(3, 1fr)", gap: 10 }}>
            {photos.map((p) => {
              const on = picked === p.url;
              const current = p.url === item.image_url;
              return (
                <button
                  key={p.url}
                  className="press"
                  aria-label={`Photo from ${p.source ?? "the web"}${current ? ", current photo" : ""}`}
                  aria-pressed={on}
                  onClick={() => setPicked(p.url)}
                  style={{ position: "relative", aspectRatio: "3 / 4", borderRadius: 16, overflow: "hidden", background: C.sunken, boxShadow: `inset 0 0 0 ${on ? 4 : 2}px ${on ? C.primary : C.border}` }}
                >
                  <img
                    src={p.url}
                    alt=""
                    referrerPolicy="no-referrer"
                    loading="lazy"
                    onError={() => setBroken((b) => new Set(b).add(p.url))}
                    style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "cover", zIndex: -0 }}
                  />
                  <span style={{ position: "absolute", inset: 0, borderRadius: 16, boxShadow: `inset 0 0 0 ${on ? 4 : 2}px ${on ? C.primary : C.border}` }} />
                  {on && (
                    <span style={{ position: "absolute", top: 6, right: 6, width: 28, height: 28, borderRadius: 14, background: C.primary, border: "2px solid #fff", display: "flex", alignItems: "center", justifyContent: "center" }}>
                      <Check size={14} strokeWidth={4} color="#fff" />
                    </span>
                  )}
                  {current && (
                    <span className="t-caption" style={{ position: "absolute", bottom: 6, left: 6, background: "#fff", borderRadius: 999, padding: "4px 8px", fontSize: 11 }}>
                      Now
                    </span>
                  )}
                </button>
              );
            })}
          </div>
        )}
      </div>
    </Sheet>
  );
}

// MARK: - Add many

export function BatchImportSheet({ listID, text: initialText, onClose }: { listID: string; text: string; onClose: () => void }) {
  const [text, setText] = useState(initialText);
  const [rows, setRows] = useState<ImportRow[]>([]);
  const [phase, setPhase] = useState<"choosing" | "importing" | "finished">("choosing");
  const [notice, setNotice] = useState<string | null>(null);
  const items = useStore((s) => s.lists.find((l) => l.id === listID)?.items ?? []);

  const summary = BatchImport.summary(rows);
  const newRows = rows.filter((r) => !r.duplicate);
  const duplicates = rows.length - newRows.length;
  const picked = rows.filter((r) => r.selected);

  const findLinks = (t = text) => {
    const found = BatchImport.rows(t, store.list(listID)?.items ?? []);
    if (!found.length) {
      setNotice("We couldn't find any links in that.");
      return;
    }
    setNotice(null);
    setRows(found);
  };
  useEffect(() => {
    if (initialText) findLinks(initialText);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const pasteFromClipboard = async () => {
    const pasted = await readClipboard();
    if (pasted == null) {
      setNotice("Your browser didn't let us read the clipboard. Paste into the box below instead.");
      return;
    }
    if (!pasted.trim()) {
      setNotice("Nothing copied yet. Copy some links first.");
      return;
    }
    setText(pasted);
    findLinks(pasted);
  };

  const setState = (url: string, state: ImportRow["state"]) => setRows((rs) => rs.map((r) => (r.url === url ? { ...r, state } : r)));

  const run = async (urls: string[]) => {
    if (!urls.length) return;
    setPhase("importing");
    let added = 0;
    let failed = 0;
    await store.importLinks(
      urls,
      listID,
      (url) => setState(url, { kind: "adding" }),
      (url, r) => {
        if (r.ok) {
          added++;
          setState(url, { kind: r.status === "full" ? "added" : "linkOnly" });
        } else {
          failed++;
          setState(url, { kind: "failed", message: errorMessage("error" in r ? r.error : null) });
        }
      },
    );
    setPhase("finished");
    store.show(added === 1 ? "1 gift added" : `${added} gifts added`, failed === 0 ? "success" : "info");
  };

  const retryFailed = () => {
    const urls = rows.filter((r) => r.selected && r.state.kind === "failed").map((r) => r.url);
    setRows((rs) => rs.map((r) => (urls.includes(r.url) ? { ...r, state: { kind: "waiting" } } : r)));
    run(urls);
  };

  const resultText = () => {
    const parts = [`${summary.added} added`];
    if (summary.linkOnly) parts.push(`${summary.linkOnly} need details`);
    if (summary.failed) parts.push(`${summary.failed} didn't work`);
    return parts.join(" · ");
  };
  const title =
    phase === "importing" ? "Adding your gifts" : phase === "finished" ? (summary.failed === 0 ? "All done!" : "Almost done") : rows.length === 0 || newRows.length ? "Add many gifts" : "Nothing new here";
  const subtitle =
    phase === "importing"
      ? "You can keep browsing. We'll keep going."
      : phase === "finished"
        ? resultText()
        : rows.length === 0
          ? "Paste a page of links and we'll add each one."
          : newRows.length === 0
            ? "Every link is already on this list."
            : newRows.length === 1
              ? "We found 1 new link."
              : `We found ${newRows.length} new links.`;

  const images = useMemo(() => {
    const m = new Map<string, string | null | undefined>();
    for (const i of items) m.set(WishLogic.linkKey(i.url), i.image_url);
    return m;
  }, [items]);

  const reviewFooter =
    rows.length > 0 && phase === "choosing" && newRows.length > 0 ? (
      <div style={{ padding: "10px 20px 8px", paddingBottom: "max(8px, env(safe-area-inset-bottom))", background: C.bg }}>
        <Chunky disabled={!picked.length} onClick={() => run(picked.map((r) => r.url))}>
          {picked.length === 1 ? "Add 1 gift" : `Add ${picked.length} gifts`}
        </Chunky>
      </div>
    ) : undefined;

  return (
    <Sheet label={title} onClose={onClose} paper footer={reviewFooter}>
      <div style={{ padding: "20px 20px 12px" }}>
        <SheetHeader title={title} subtitle={subtitle} onClose={onClose} />
      </div>
      <div style={{ padding: "0 20px 20px", display: "flex", flexDirection: "column", gap: 14 }}>
        {rows.length === 0 && (
          <>
            <Chunky onClick={pasteFromClipboard}>
              <ClipboardPaste size={20} strokeWidth={2.6} /> Paste what I copied
            </Chunky>
            <span className="t-foot c-muted" style={{ fontWeight: 900, marginTop: 4 }}>
              Or type or paste below
            </span>
            <div className="field" style={{ background: "#fff", alignItems: "stretch", padding: 0 }}>
              <textarea
                aria-label="Links"
                value={text}
                placeholder="Links, a message or a notes page"
                autoCapitalize="none"
                autoCorrect="off"
                spellCheck={false}
                onChange={(e) => setText(e.target.value)}
                style={{ minHeight: 160, padding: 14, resize: "vertical", fontWeight: 600 }}
              />
            </div>
            {notice && (
              <span className="t-sub" role="alert" style={{ color: C.danger, display: "flex", gap: 6, alignItems: "center" }}>
                <AlertCircle size={18} fill={C.danger} color="#fff" /> {notice}
              </span>
            )}
            <Chunky variant="white" disabled={!text.trim()} onClick={() => findLinks()}>
              Find links
            </Chunky>
            <div className="t-foot" style={{ display: "flex", gap: 8, padding: 14, borderRadius: 16, background: C.sunTint, color: C.outline, fontWeight: 600 }}>
              <Lightbulb size={16} fill={C.outline} style={{ flex: "none", marginTop: 1 }} /> Tip: select part of a shop's page and copy it. Every product link in it comes along.
            </div>
          </>
        )}

        {rows.length > 0 && phase === "choosing" && newRows.length === 0 && (
          <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 16, textAlign: "center" }}>
            <div style={{ marginTop: 24 }}>
              <IconBadge icon={Check} tint={C.mintTint} ink={C.mintInk} size={84} />
            </div>
            <span className="t-title3">{rows.length === 1 ? "You already have it" : `You already have all ${rows.length}`}</span>
            <span className="t-sub c-muted" style={{ fontWeight: 600 }}>
              Copy some different links and try again.
            </span>
            <Chunky onClick={onClose}>Back to my list</Chunky>
            <Chunky
              variant="white"
              onClick={() => {
                setRows([]);
                setText("");
              }}
            >
              Paste other links
            </Chunky>
          </div>
        )}

        {rows.length > 0 && phase === "choosing" && newRows.length > 0 && (
          <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
            <div style={{ display: "flex", alignItems: "center" }}>
              <span className="t-sub c-muted" style={{ flex: 1 }}>
                {picked.length === 1 ? "1 picked" : `${picked.length} picked`}
              </span>
              <button
                className="t-sub c-primary"
                style={{ minHeight: 44 }}
                onClick={() => {
                  const all = picked.length !== newRows.length;
                  setRows((rs) => rs.map((r) => (r.duplicate ? r : { ...r, selected: all })));
                }}
              >
                {picked.length === newRows.length ? "Pick none" : "Pick all"}
              </button>
            </div>
            {rows.map(
              (r) =>
                !r.duplicate && (
                  <button
                    key={r.url}
                    className="wb-card"
                    aria-pressed={r.selected}
                    onClick={() => setRows((rs) => rs.map((x) => (x.url === r.url ? { ...x, selected: !x.selected } : x)))}
                    style={{ display: "flex", alignItems: "center", gap: 12, padding: 12, minHeight: 60, borderRadius: 18, textAlign: "left" }}
                  >
                    <span
                      style={{
                        width: 28,
                        height: 28,
                        borderRadius: 9,
                        flex: "none",
                        background: r.selected ? C.success : "#fff",
                        border: `2px solid ${r.selected ? "#0D6646" : C.edge}`,
                        display: "flex",
                        alignItems: "center",
                        justifyContent: "center",
                      }}
                    >
                      {r.selected && <Check size={15} strokeWidth={4} color="#fff" />}
                    </span>
                    <span style={{ minWidth: 0 }}>
                      <span className="t-sub clamp-2" style={{ display: "block" }}>
                        {WishLogic.titleFromURL(r.url) ?? BatchImport.detail(r.url)}
                      </span>
                      <span className="t-foot c-muted clamp-1" style={{ display: "block", fontWeight: 600 }}>
                        {WishLogic.host(r.url)}
                      </span>
                    </span>
                  </button>
                ),
            )}
            {duplicates > 0 && (
              <div className="t-sub" style={{ display: "flex", gap: 8, alignItems: "center", padding: 14, borderRadius: 16, background: C.mintTint, color: C.mintInk }}>
                <CheckCircle2 size={18} fill={C.mintInk} color="#fff" style={{ flex: "none" }} />
                {duplicates === 1 ? "1 is already on this list, so we'll skip it" : `${duplicates} are already on this list, so we'll skip them`}
              </div>
            )}
          </div>
        )}

        {phase !== "choosing" && (
          <>
            <div className="wb-card" style={{ padding: 18, display: "flex", flexDirection: "column", gap: 12, alignItems: "center" }}>
              <span className="t-large" aria-label={`${summary.finished} of ${summary.total} done`}>
                {summary.finished} / {summary.total}
              </span>
              <div style={{ width: "100%", height: 18, borderRadius: 9, background: C.sunken, overflow: "hidden" }} aria-hidden>
                <div
                  style={{
                    height: "100%",
                    width: `max(18px, ${(summary.finished / Math.max(summary.total, 1)) * 100}%)`,
                    background: C.success,
                    borderRadius: 9,
                    transition: "width .35s cubic-bezier(.3,1.3,.5,1)",
                  }}
                />
              </div>
            </div>
            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(58px, 1fr))", gap: 10 }} aria-hidden>
              {picked.map((r) => {
                const done = r.state.kind === "added" || r.state.kind === "linkOnly";
                const img = images.get(WishLogic.linkKey(r.url));
                return (
                  <div
                    key={r.url}
                    style={{
                      aspectRatio: "1",
                      borderRadius: 14,
                      overflow: "hidden",
                      background: done ? C.mintTint : r.state.kind === "failed" ? C.pinkTint : "#fff",
                      border: `2px solid ${r.state.kind === "adding" ? C.primary : C.border}`,
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "center",
                      color: C.primary,
                    }}
                  >
                    {done && img ? (
                      <ProductImage src={img} style={{ width: "100%", height: "100%" }} />
                    ) : done ? (
                      <GiftIcon size={20} color={C.mintInk} fill={C.mintInk} />
                    ) : r.state.kind === "adding" ? (
                      <Spinner />
                    ) : r.state.kind === "failed" ? (
                      <X size={18} strokeWidth={4} color={C.danger} />
                    ) : null}
                  </div>
                );
              })}
            </div>
            <div style={{ display: "flex", flexDirection: "column", gap: 12, paddingTop: 4 }}>
              {phase === "importing" ? (
                <Chunky variant="white" onClick={onClose}>
                  Keep browsing
                </Chunky>
              ) : (
                <>
                  <Chunky variant="green" onClick={onClose}>
                    See my list
                  </Chunky>
                  {summary.failed > 0 && (
                    <Chunky variant="white" onClick={retryFailed}>
                      Try the failed ones again
                    </Chunky>
                  )}
                </>
              )}
            </div>
            {phase === "finished" &&
              picked.map(
                (r) =>
                  r.state.kind === "failed" && (
                    <span key={r.url} className="t-foot" style={{ color: C.danger, display: "flex", gap: 6 }}>
                      <AlertCircle size={16} style={{ flex: "none" }} /> {WishLogic.host(r.url)}: {r.state.message}
                    </span>
                  ),
              )}
          </>
        )}
      </div>
    </Sheet>
  );
}

// MARK: - Remind (web: adds an event with an alert to the person's calendar)

const QUICK_TIMES: [number, number][] = [
  [9, 0],
  [12, 0],
  [15, 0],
  [18, 0],
  [20, 0],
];
type Repeat = "once" | "daily" | "weekly" | "monthly";
const timeText = (h: number, m: number) => new Date(2000, 0, 1, h, m).toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
const startOfDay = (d: Date) => new Date(d.getFullYear(), d.getMonth(), d.getDate());

export function ReminderSheet({ item, listName, onClose }: { item: WishItem; listName: string; onClose: () => void }) {
  const now = useRef(new Date()).current;
  const initial = (() => {
    const h = now.getHours(),
      m = now.getMinutes();
    const next = QUICK_TIMES.find(([qh, qm]) => qh > h || (qh === h && qm > m));
    if (next) return { day: startOfDay(now), hour: next[0], minute: next[1] };
    return { day: new Date(startOfDay(now).getTime() + 86400000), hour: 9, minute: 0 };
  })();
  const [day, setDay] = useState(initial.day);
  const [hour, setHour] = useState(initial.hour);
  const [minute, setMinute] = useState(initial.minute);
  const [custom, setCustom] = useState(false);
  const [repeats, setRepeats] = useState<Repeat>("once");
  const week = Array.from({ length: 7 }, (_, i) => new Date(startOfDay(now).getTime() + i * 86400000));
  const fire = new Date(day.getFullYear(), day.getMonth(), day.getDate(), hour, minute);
  const valid = repeats !== "once" || fire > new Date();
  const sameDay = (a: Date, b: Date) => a.toDateString() === b.toDateString();
  const dayWord = sameDay(day, now) ? "Today" : sameDay(day, week[1]) ? "Tomorrow" : day.toLocaleDateString([], { weekday: "short", month: "short", day: "numeric" });
  const summary =
    repeats === "daily"
      ? `Every day at ${timeText(hour, minute)}`
      : repeats === "weekly"
        ? `Every ${day.toLocaleDateString([], { weekday: "long" })} at ${timeText(hour, minute)}`
        : repeats === "monthly"
          ? `Monthly on day ${day.getDate()} at ${timeText(hour, minute)}`
          : `${dayWord} ${timeText(hour, minute)}`;

  const addToCalendar = () => {
    const stamp = (d: Date) => d.toISOString().replace(/[-:]/g, "").replace(/\.\d{3}/, "");
    const esc = (s: string) => s.replace(/[\\,;]/g, (c) => "\\" + c).replace(/\n/g, "\\n");
    const brand = displayBrand(item);
    const desc = [WishLogic.formatPrice(item.price), brand !== "Unknown" ? brand : null].filter(Boolean).join(" · ");
    const link = openURL(item) ?? item.url;
    const rrule = repeats === "daily" ? "RRULE:FREQ=DAILY" : repeats === "weekly" ? "RRULE:FREQ=WEEKLY" : repeats === "monthly" ? "RRULE:FREQ=MONTHLY" : null;
    const ics = [
      "BEGIN:VCALENDAR",
      "VERSION:2.0",
      "PRODID:-//Wishbone//Web//EN",
      "BEGIN:VEVENT",
      `UID:wb-${item.id}@wishbone`,
      `DTSTAMP:${stamp(new Date())}`,
      `DTSTART:${stamp(fire)}`,
      `DTEND:${stamp(new Date(fire.getTime() + 15 * 60000))}`,
      rrule,
      `SUMMARY:${esc(displayTitle(item))}`,
      `DESCRIPTION:${esc(`${listName}${desc ? "\n" + desc : ""}\n${link}`)}`,
      `URL:${link}`,
      "BEGIN:VALARM",
      "ACTION:DISPLAY",
      `DESCRIPTION:${esc(displayTitle(item))}`,
      "TRIGGER:PT0M",
      "END:VALARM",
      "END:VEVENT",
      "END:VCALENDAR",
    ]
      .filter(Boolean)
      .join("\r\n");
    const a = document.createElement("a");
    a.href = URL.createObjectURL(new Blob([ics], { type: "text/calendar" }));
    a.download = "wishbone-reminder.ics";
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 5000);
    store.show(`Reminder ready for ${summary.charAt(0).toLowerCase() + summary.slice(1)}. Open it to add it to your calendar.`, "success");
    onClose();
  };

  const pill = (label: string, on: boolean, onClick: () => void, key?: string) => (
    <button key={key ?? label} onClick={onClick} aria-pressed={on} className={`chip${on ? " on" : ""}`} style={{ width: "100%", padding: "0 6px" }}>
      {label}
    </button>
  );

  return (
    <Sheet
      label="Remind me"
      onClose={onClose}
      paper
      footer={
        <div style={{ padding: "12px 20px 8px", paddingBottom: "max(8px, env(safe-area-inset-bottom))", borderTop: `2px solid ${C.border}`, background: C.bg }}>
          <p className="t-sub c-muted" style={{ textAlign: "center", margin: "0 0 10px", fontWeight: 700 }}>
            {valid ? `You'll be reminded ${summary.charAt(0).toLowerCase() + summary.slice(1)}` : "Pick a time later than now"}
          </p>
          <Chunky disabled={!valid} onClick={addToCalendar}>
            <Calendar size={20} strokeWidth={2.6} /> Add to my calendar
          </Chunky>
        </div>
      }
    >
      <div style={{ padding: "20px 20px 16px", display: "flex", flexDirection: "column", gap: 22 }}>
        <SheetHeader title="Remind me" subtitle={displayTitle(item)} onClose={onClose} />
        <div>
          <div className="t-headline" style={{ fontWeight: 900, marginBottom: 10 }}>
            Day
          </div>
          <div style={{ display: "flex", gap: 6 }}>
            {week.map((d) => {
              const on = sameDay(d, day);
              return (
                <button
                  key={d.toISOString()}
                  aria-pressed={on}
                  onClick={() => setDay(d)}
                  className="press"
                  style={{
                    flex: 1,
                    minHeight: 62,
                    borderRadius: 14,
                    background: on ? C.text : "#fff",
                    color: on ? "#fff" : C.text,
                    border: `2px solid ${on ? C.text : C.border}`,
                    display: "flex",
                    flexDirection: "column",
                    alignItems: "center",
                    justifyContent: "center",
                    gap: 2,
                  }}
                >
                  <span style={{ fontSize: 11, fontWeight: 800 }}>{sameDay(d, now) ? "Today" : d.toLocaleDateString([], { weekday: "short" })}</span>
                  <span className="t-title3">{d.getDate()}</span>
                </button>
              );
            })}
          </div>
          <label className="t-sub c-primary" style={{ display: "flex", alignItems: "center", gap: 8, marginTop: 10, minHeight: 44 }}>
            <Calendar size={18} /> Another day:
            <input
              type="date"
              min={startOfDay(now).toISOString().slice(0, 10)}
              onChange={(e) => {
                const [y, mo, da] = e.target.value.split("-").map(Number);
                if (y) setDay(new Date(y, mo - 1, da));
              }}
              style={{ border: `2px solid ${C.border}`, borderRadius: 12, padding: "6px 8px", fontWeight: 700 }}
            />
          </label>
        </div>
        <div>
          <div className="t-headline" style={{ fontWeight: 900, marginBottom: 10 }}>
            Time
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(3, 1fr)", gap: 8 }}>
            {QUICK_TIMES.map(([h, m]) =>
              pill(timeText(h, m), !custom && hour === h && minute === m, () => {
                setHour(h);
                setMinute(m);
                setCustom(false);
              }),
            )}
            {pill(custom ? timeText(hour, minute) : "Other…", custom, () => setCustom(true), "other")}
          </div>
          {custom && (
            <input
              type="time"
              aria-label="Time"
              value={`${String(hour).padStart(2, "0")}:${String(minute).padStart(2, "0")}`}
              onChange={(e) => {
                const [h, m] = e.target.value.split(":").map(Number);
                if (!Number.isNaN(h)) {
                  setHour(h);
                  setMinute(m || 0);
                }
              }}
              style={{ marginTop: 10, width: "100%", minHeight: 52, border: `2px solid ${C.edge}`, borderRadius: 16, padding: "0 14px", fontSize: 20, fontWeight: 800, background: "#fff" }}
            />
          )}
        </div>
        <div>
          <div className="t-headline" style={{ fontWeight: 900, marginBottom: 10 }}>
            Repeat
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, 1fr)", gap: 8 }}>
            {(["once", "daily", "weekly", "monthly"] as Repeat[]).map((r) => pill(r.charAt(0).toUpperCase() + r.slice(1), repeats === r, () => setRepeats(r)))}
          </div>
        </div>
      </div>
    </Sheet>
  );
}
