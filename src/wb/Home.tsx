// Web version of ios/Wishbone/Views/HomeView.swift and ListRows.swift.
import { useEffect, useRef, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { LucideIcon, ClipboardPaste, Gift as GiftIcon, Hash, Menu as Lines, Lock, Plus, Settings, Trash2, Users } from "lucide-react";
import { Gift, WishLogic, Wishlist, isOwnedHere, listSummary, openURL } from "./logic";
import { store, useWB } from "./store";
import { C, Chunky, ConfirmSheet, IconBadge, IconTile, OCCASION_STYLE, ProductImage, readClipboard } from "./ui";
import { ChooseListSheet, CreateListSheet, PinEntrySheet, SettingsSheet } from "./sheets";

export type HomeTab = "lists" | "friends";

export default function Home() {
  const s = useWB();
  const navigate = useNavigate();
  const location = useLocation();
  const [tab, setTab] = useState<HomeTab>((location.state as { tab?: HomeTab } | null)?.tab === "friends" ? "friends" : "lists");
  const [showCreate, setShowCreate] = useState(false);
  const [showSettings, setShowSettings] = useState(false);
  const [showPin, setShowPin] = useState(false);
  const [pasted, setPasted] = useState<string[] | null>(null);
  const [giftMenu, setGiftMenu] = useState<Gift | null>(null);

  const sorted = store.sortedLists();
  const myLists = sorted.filter(isOwnedHere);
  const friendLists = sorted.filter((l) => !isOwnedHere(l));

  useEffect(() => {
    store.loadGifts();
  }, []);
  useEffect(() => {
    navigate(".", { replace: true, state: { tab } });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tab]);

  const open = (id: string) => navigate(`/l/${id}`);

  const pasteCopiedLinks = async () => {
    const text = await readClipboard();
    if (text == null) {
      store.show("Your browser blocked the clipboard. Open a list and paste the link there.", "info");
      return;
    }
    const urls = WishLogic.extractURLs(text);
    if (!urls.length) {
      store.show("Copy a product link first, then tap here.", "info");
      return;
    }
    setPasted(urls);
  };

  const addPasted = async (urls: string[], id: string) => {
    setPasted(null);
    setTab("lists");
    open(id);
    const result = await store.receive(urls, id);
    if (result.added > 0) store.show(result.added === 1 ? "Added 1 gift" : `Added ${result.added} gifts`, "success");
    else if (result.skipped > 0) store.show(result.skipped === 1 ? "That gift is already on this list" : "Those gifts are already on this list", "info");
    else store.show("Couldn't add that link. Check your connection and try again.", "error");
  };

  const addGift = async (gift: Gift, listID: string) => {
    setGiftMenu(null);
    try {
      await store.addItem(listID, gift.product_url);
      store.show(`Added to ${store.list(listID)?.name ?? "your list"}`, "success");
    } catch (e) {
      store.showError(e);
    }
  };

  const header = (title: string, trailing: React.ReactNode) => (
    <div style={{ display: "flex", alignItems: "center", gap: 8, paddingTop: 8 }}>
      <IconTile icon={Settings} label="Settings" size={48} onClick={() => setShowSettings(true)} />
      <h1 className="t-title clamp-1" style={{ flex: 1, textAlign: "center", margin: 0 }}>
        {title}
      </h1>
      {trailing}
    </div>
  );

  const items = myLists.flatMap((l) => l.items);
  const total = WishLogic.totals(items).total;
  const statTile = (value: string, label: string, ink: string, aria?: string) => (
    <div
      aria-label={aria ?? `${value} ${label}`}
      style={{ flex: 1, background: "#fff", border: `2px solid ${C.border}`, borderRadius: 16, padding: "10px 6px", textAlign: "center", display: "flex", flexDirection: "column", gap: 2 }}
    >
      <span className="t-title3 clamp-1" style={{ color: ink }} aria-hidden>
        {value}
      </span>
      <span className="t-foot c-muted" style={{ fontWeight: 900 }} aria-hidden>
        {label}
      </span>
    </div>
  );

  return (
    <div className="wb" style={{ paddingBottom: "calc(100px + env(safe-area-inset-bottom))" }}>
      <main className="wb-page" style={{ padding: "max(8px, env(safe-area-inset-top)) 0 16px" }}>
        {tab === "lists" ? (
          <>
            <div style={{ padding: "8px 20px", display: "flex", flexDirection: "column", gap: 16 }}>
              {header(
                "My Wishlists",
                <IconTile icon={ClipboardPaste} label="Add a copied link" size={48} tint={C.pinkTint} ink={C.primaryInk} edge="#E88AA3" onClick={pasteCopiedLinks} />,
              )}
              {myLists.length === 0 ? (
                <div className="wb-card" style={{ borderRadius: 24, padding: "28px 16px", display: "flex", flexDirection: "column", alignItems: "center", gap: 14, textAlign: "center" }}>
                  <IconBadge icon={GiftIcon} tint={C.pinkTint} ink={C.pinkInk} size={88} />
                  <h2 className="t-title2" style={{ margin: 0 }}>
                    Make your first wishlist
                  </h2>
                  <p className="t-body c-muted" style={{ margin: 0, fontWeight: 600 }}>
                    Tap New list below, then paste links from any shop. Everything stays in this browser, no account needed.
                  </p>
                </div>
              ) : (
                <div style={{ display: "flex", gap: 8 }}>
                  {statTile(String(myLists.length), myLists.length === 1 ? "List" : "Lists", C.text)}
                  {statTile(String(items.length), items.length === 1 ? "Gift" : "Gifts", C.text)}
                  {statTile(WishLogic.formatShortTotal(total), "Total", C.primaryInk, `Total ${WishLogic.formatTotal(total)}`)}
                </div>
              )}
            </div>
            <ListRows lists={myLists} onOpen={open} />
            {s.giftsEnabled && s.gifts.length > 0 && (
              <section style={{ paddingTop: 16 }} aria-label="Gift ideas">
                <div style={{ display: "flex", alignItems: "baseline", padding: "0 20px 10px" }}>
                  <h2 className="t-title3" style={{ margin: 0, flex: 1 }}>
                    Gift ideas
                  </h2>
                  <span className="t-foot c-muted">Recently added by others</span>
                </div>
                <div className="hscroll" style={{ gap: 12, padding: "2px 20px 6px" }}>
                  {s.gifts.map((g) => (
                    <GiftCard key={g.id} gift={g} onMenu={() => setGiftMenu(g)} />
                  ))}
                </div>
              </section>
            )}
          </>
        ) : (
          <>
            <div style={{ padding: "8px 20px" }}>
              {header("Friends", <IconTile icon={Hash} label="Open a friend's list with a PIN" size={48} tint={C.skyTint} ink={C.skyInk} edge="#9CC3EC" onClick={() => setShowPin(true)} />)}
            </div>
            <ListRows lists={friendLists} onOpen={open} />
            <div style={{ padding: "8px 20px" }}>
              <div style={{ background: C.skyTint, borderRadius: 24, padding: 20, display: "flex", flexDirection: "column", gap: 12, marginTop: friendLists.length ? 8 : 0 }}>
                <h2 className="t-title3" style={{ margin: 0, color: C.blueEdge }}>
                  {friendLists.length ? "Got another PIN?" : "Got a PIN from a friend?"}
                </h2>
                <p className="t-body" style={{ margin: 0, color: "#1F4E7A" }}>
                  Type it in to see their list and claim a gift, so nobody buys it twice.
                </p>
                <Chunky variant="blue" height={56} onClick={() => setShowPin(true)}>
                  <Hash size={20} strokeWidth={2.8} /> Open a friend's list
                </Chunky>
              </div>
            </div>
          </>
        )}
      </main>

      <div style={{ position: "fixed", left: 0, right: 0, bottom: 0, zIndex: 20 }}>
        {s.recentlyRemoved && <UndoBar key={s.recentlyRemoved.id} name={s.recentlyRemoved.name} onUndo={() => store.undoRemove()} />}
        <BottomBar tab={tab} onTab={setTab} onNew={() => setShowCreate(true)} />
      </div>

      {showCreate && (
        <CreateListSheet
          onClose={() => setShowCreate(false)}
          onCreate={(name, occasion) => {
            const list = store.createList(name, occasion);
            setShowCreate(false);
            setTab("lists");
            open(list.id);
          }}
        />
      )}
      {pasted && <ChooseListSheet count={pasted.length} onClose={() => setPasted(null)} onPick={(id) => addPasted(pasted, id)} />}
      {showSettings && (
        <SettingsSheet
          onClose={() => setShowSettings(false)}
          onOpenList={(id) => {
            setShowSettings(false);
            open(id);
          }}
        />
      )}
      {showPin && (
        <PinEntrySheet
          onClose={() => setShowPin(false)}
          onOpened={(id) => {
            setShowPin(false);
            setTab("friends");
            open(id);
          }}
        />
      )}
      {giftMenu && (
        <ConfirmSheet
          title={giftMenu.title ?? "Gift idea"}
          actions={[
            { label: "Open Product", onClick: () => (window.open(openURL({ url: giftMenu.product_url, affiliate_url: giftMenu.affiliate_url }) ?? giftMenu.product_url, "_blank", "noopener"), setGiftMenu(null)) },
            ...sorted.map((l) => ({ label: `Add to ${l.name}`, onClick: () => addGift(giftMenu, l.id) })),
          ]}
          onCancel={() => setGiftMenu(null)}
        />
      )}
    </div>
  );
}

// MARK: - Rows

/**
 * Home's wishlists as compact rows.
 * - Click: open the list.
 * - Drag the grip: move it (or Alt + arrow keys).
 * - Swipe left: delete, with Undo (or the Delete key).
 */
function ListRows({ lists, onOpen }: { lists: Wishlist[]; onOpen: (id: string) => void }) {
  const [drag, setDrag] = useState<{ id: string; startY: number; dy: number } | null>(null);
  const [swiped, setSwiped] = useState<string | null>(null);
  const ROW = 82; // 72 row + 10 gap

  const ids = lists.map((l) => l.id);
  const move = (id: string, step: number) => {
    const i = ids.indexOf(id);
    const j = i + step;
    if (i < 0 || j < 0 || j >= ids.length) return;
    const next = [...ids];
    [next[i], next[j]] = [next[j], next[i]];
    store.reorder(next);
  };

  const target = drag ? Math.max(0, Math.min(ids.length - 1, ids.indexOf(drag.id) + Math.round(drag.dy / ROW))) : -1;
  const offsetFor = (index: number, id: string) => {
    if (!drag) return 0;
    const from = ids.indexOf(drag.id);
    if (id === drag.id) return drag.dy;
    if (from < target && index > from && index <= target) return -ROW;
    if (from > target && index < from && index >= target) return ROW;
    return 0;
  };

  const startDrag = (e: React.PointerEvent, id: string) => {
    e.preventDefault();
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
    setSwiped(null);
    setDrag({ id, startY: e.clientY, dy: 0 });
  };
  const moveDrag = (e: React.PointerEvent) => drag && setDrag({ ...drag, dy: e.clientY - drag.startY });
  const endDrag = () => {
    if (!drag) return;
    const from = ids.indexOf(drag.id);
    if (target !== from && target >= 0) {
      const next = ids.filter((x) => x !== drag.id);
      next.splice(target, 0, drag.id);
      store.reorder(next);
    }
    setDrag(null);
  };

  if (!lists.length) return null;
  return (
    <ul style={{ listStyle: "none", margin: 0, padding: "5px 20px", display: "flex", flexDirection: "column", gap: 10 }} aria-label="Wishlists">
      {lists.map((l, index) => (
        <ListRow
          key={l.id}
          list={l}
          offset={offsetFor(index, l.id)}
          dragging={drag?.id === l.id}
          animating={!!drag}
          open={swiped === l.id}
          onSwipe={(o) => setSwiped(o ? l.id : swiped === l.id ? null : swiped)}
          onOpen={() => (swiped ? setSwiped(null) : onOpen(l.id))}
          onDelete={() => {
            setSwiped(null);
            store.removeList(l.id);
          }}
          onMove={(step) => move(l.id, step)}
          gripHandlers={{
            onPointerDown: (e) => startDrag(e, l.id),
            onPointerMove: moveDrag,
            onPointerUp: endDrag,
            onPointerCancel: endDrag,
          }}
        />
      ))}
    </ul>
  );
}

function ListRow({
  list,
  offset,
  dragging,
  animating,
  open,
  onSwipe,
  onOpen,
  onDelete,
  onMove,
  gripHandlers,
}: {
  list: Wishlist;
  offset: number;
  dragging: boolean;
  animating: boolean;
  open: boolean;
  onSwipe: (open: boolean) => void;
  onOpen: () => void;
  onDelete: () => void;
  onMove: (step: number) => void;
  gripHandlers: React.DOMAttributes<HTMLSpanElement>;
}) {
  const REVEAL = 92;
  const [dx, setDx] = useState<number | null>(null);
  const start = useRef<{ x: number; y: number; base: number; horizontal: boolean | null; moved: boolean } | null>(null);
  const shown = dx ?? (open ? -REVEAL : 0);
  const owned = isOwnedHere(list);
  const verb = owned ? "Delete" : "Remove";

  const onPointerDown = (e: React.PointerEvent) => {
    if (e.button !== 0) return;
    start.current = { x: e.clientX, y: e.clientY, base: open ? -REVEAL : 0, horizontal: null, moved: false };
  };
  const onPointerMove = (e: React.PointerEvent) => {
    const s = start.current;
    if (!s) return;
    const mx = e.clientX - s.x,
      my = e.clientY - s.y;
    if (s.horizontal == null && Math.hypot(mx, my) > 8) {
      s.horizontal = Math.abs(mx) > Math.abs(my);
      if (s.horizontal) (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
    }
    if (s.horizontal) {
      s.moved = true;
      setDx(Math.min(0, s.base + mx));
    }
  };
  const onPointerUp = () => {
    const s = start.current;
    start.current = null;
    if (!s?.moved || dx == null) {
      setDx(null);
      return;
    }
    const width = (document.querySelector(`[data-row="${list.id}"]`) as HTMLElement)?.offsetWidth ?? 360;
    if (dx < -width * 0.6) onDelete();
    else onSwipe(dx < -REVEAL / 2);
    setDx(null);
    // Swallow the click that follows a swipe.
    const block = (ev: Event) => {
      ev.stopPropagation();
      ev.preventDefault();
    };
    window.addEventListener("click", block, { capture: true, once: true });
    setTimeout(() => window.removeEventListener("click", block, { capture: true }), 0);
  };

  const images = list.items.map((i) => i.image_url).filter(Boolean).slice(0, 4) as string[];
  const tint = OCCASION_STYLE[list.occasion].tint;

  return (
    <li
      data-row={list.id}
      style={{
        position: "relative",
        transform: `translateY(${offset}px) scale(${dragging ? 1.03 : 1})`,
        transition: dragging ? "box-shadow .2s" : animating ? "transform .25s cubic-bezier(.3,1.2,.5,1)" : "transform .2s",
        zIndex: dragging ? 5 : 1,
        touchAction: "pan-y",
      }}
    >
      <div style={{ position: "absolute", inset: 0, borderRadius: 20, background: C.danger, display: "flex", justifyContent: "flex-end", overflow: "hidden" }}>
        <button
          aria-hidden={!open}
          tabIndex={open ? 0 : -1}
          onClick={onDelete}
          style={{ width: REVEAL, color: "#fff", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 2, fontWeight: 800, fontSize: 14 }}
        >
          <Trash2 size={20} strokeWidth={2.6} />
          {verb}
        </button>
      </div>
      <div
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={onPointerUp}
        onPointerCancel={onPointerUp}
        style={{
          position: "relative",
          display: "flex",
          alignItems: "center",
          gap: 12,
          minHeight: 72,
          padding: "0 4px 0 10px",
          background: "#fff",
          border: `2px solid ${C.border}`,
          borderRadius: 20,
          transform: `translateX(${shown}px)`,
          transition: dx == null ? "transform .25s cubic-bezier(.3,1.2,.5,1)" : "none",
          boxShadow: dragging ? "0 12px 30px rgba(43,34,51,.18)" : "none",
        }}
      >
        <button
          onClick={onOpen}
          onKeyDown={(e) => {
            const step = e.altKey && e.key === "ArrowUp" ? -1 : e.altKey && e.key === "ArrowDown" ? 1 : 0;
            if (step) {
              e.preventDefault();
              onMove(step);
            } else if (e.key === "Delete" || (e.key === "Backspace" && (e.metaKey || e.ctrlKey))) {
              e.preventDefault();
              onDelete();
            }
          }}
          aria-label={`${list.name}, ${list.share ? (list.share.ownerToken ? "Shared" : "Friend's list") : "Private"}, ${listSummary(list)}`}
          title="Open the list"
          style={{ flex: 1, minWidth: 0, display: "flex", alignItems: "center", gap: 12, minHeight: 68, textAlign: "left" }}
        >
          <span aria-hidden style={{ width: 52, height: 52, flex: "none", borderRadius: 14, background: tint, padding: 4, display: "grid", gridTemplateColumns: "1fr 1fr", gap: 3 }}>
            {[0, 1, 2, 3].map((i) =>
              images[i] ? (
                <ProductImage key={i} src={images[i]} tint="#fff" style={{ borderRadius: 6, width: "100%", height: "100%" }} />
              ) : (
                <span key={i} style={{ background: "#fff", borderRadius: 6 }} />
              ),
            )}
          </span>
          <span style={{ minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
            <span style={{ display: "flex", alignItems: "center", gap: 6, minWidth: 0 }}>
              <span className="t-headline clamp-1" style={{ fontWeight: 900 }}>
                {list.name}
              </span>
              {list.share ? <Users size={13} strokeWidth={2.8} fill={C.muted} color={C.muted} style={{ flex: "none", opacity: 0.8 }} /> : <Lock size={13} strokeWidth={2.8} color={C.muted} style={{ flex: "none", opacity: 0.8 }} />}
            </span>
            <span className="t-sub c-muted clamp-1" style={{ fontWeight: 700 }}>
              {listSummary(list)}
            </span>
          </span>
        </button>
        <span
          {...gripHandlers}
          aria-hidden
          title="Drag to move"
          style={{ width: 44, height: 44, flex: "none", display: "flex", alignItems: "center", justifyContent: "center", color: C.muted, opacity: 0.75, cursor: "grab", touchAction: "none" }}
        >
          <Lines size={22} strokeWidth={2.8} />
        </span>
      </div>
    </li>
  );
}

/** "Deleted Bre · Undo", above the bottom bar for a few seconds. */
function UndoBar({ name, onUndo }: { name: string; onUndo: () => void }) {
  return (
    <div className="wb-page" style={{ padding: "0 16px 10px", animation: "wb-up .3s cubic-bezier(.2,.9,.25,1)" }} role="status" aria-live="polite">
      <div style={{ background: C.text, borderRadius: 20, display: "flex", alignItems: "center", gap: 12, padding: "4px 8px 4px 18px", boxShadow: "0 4px 12px rgba(0,0,0,.2)" }}>
        <Trash2 size={16} strokeWidth={2.6} color={C.pinkTint} fill={C.pinkTint} aria-hidden />
        <span className="t-sub clamp-1" style={{ color: "#fff", flex: 1 }}>
          Deleted {name}
        </span>
        <button onClick={onUndo} aria-label="Undo delete" style={{ minHeight: 44, display: "flex", alignItems: "center" }}>
          <span className="t-sub" style={{ background: "#fff", color: C.text, borderRadius: 999, padding: "0 18px", minHeight: 40, display: "flex", alignItems: "center", fontWeight: 900 }}>
            Undo
          </span>
        </button>
      </div>
    </div>
  );
}

/** The bar stuck to the bottom of Home: Lists, a raised New list button, Friends. */
function BottomBar({ tab, onTab, onNew }: { tab: HomeTab; onTab: (t: HomeTab) => void; onNew: () => void }) {
  const tabButton = (value: HomeTab, title: string, Icon: LucideIcon, tint: string, ink: string) => {
    const on = tab === value;
    return (
      <button
        role="tab"
        aria-selected={on}
        aria-label={title}
        onClick={() => onTab(value)}
        style={{ flex: 1, minHeight: 56, display: "flex", flexDirection: "column", alignItems: "center", gap: 4, color: on ? ink : C.muted }}
      >
        <span style={{ width: 60, height: 34, borderRadius: 12, background: on ? tint : "transparent", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <Icon size={21} strokeWidth={2.5} fill={on ? "currentColor" : "none"} fillOpacity={on ? 0.25 : 0} />
        </span>
        <span className="t-caption" style={{ fontWeight: 900 }}>
          {title}
        </span>
      </button>
    );
  };
  return (
    <nav style={{ background: "#fff", borderTop: `2px solid ${C.border}`, paddingBottom: "env(safe-area-inset-bottom)" }}>
      <div className="wb-page" role="tablist" style={{ display: "flex", alignItems: "flex-start", padding: "8px 12px 2px" }}>
        {tabButton("lists", "Lists", GiftIcon, C.pinkTint, C.primaryInk)}
        <div style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", gap: 4, marginTop: -26 }}>
          <span style={{ background: "#fff", borderRadius: 26, padding: 5 }}>
            <Chunky full={false} height={60} radius={22} depth={6} aria-label="New wishlist" onClick={onNew} style={{ width: 64, padding: 0, marginBottom: 6 }}>
              <Plus size={28} strokeWidth={3.4} />
            </Chunky>
          </span>
          <span className="t-caption c-primary" aria-hidden style={{ fontWeight: 900, marginTop: -6 }}>
            New list
          </span>
        </div>
        {tabButton("friends", "Friends", Users, C.skyTint, C.skyInk)}
      </div>
    </nav>
  );
}

function GiftCard({ gift, onMenu }: { gift: Gift; onMenu: () => void }) {
  const price = WishLogic.formatPrice(gift.price);
  const hold = useRef<ReturnType<typeof setTimeout>>();
  const held = useRef(false);
  const link = openURL({ url: gift.product_url, affiliate_url: gift.affiliate_url });
  return (
    <button
      className="wb-card press"
      title="Opens the product. Right-click or touch and hold to add it to a wishlist."
      onClick={() => {
        if (held.current) return (held.current = false);
        if (link) window.open(link, "_blank", "noopener,noreferrer");
      }}
      onContextMenu={(e) => {
        e.preventDefault();
        onMenu();
      }}
      onPointerDown={(e) => {
        if (e.pointerType !== "touch") return;
        held.current = false;
        hold.current = setTimeout(() => {
          held.current = true;
          onMenu();
        }, 500);
      }}
      onPointerUp={() => clearTimeout(hold.current)}
      onPointerLeave={() => clearTimeout(hold.current)}
      onPointerCancel={() => clearTimeout(hold.current)}
      style={{ flex: "none", width: 160, padding: 8, borderRadius: 18, display: "flex", flexDirection: "column", gap: 6, WebkitTouchCallout: "none" } as React.CSSProperties}
    >
      <ProductImage src={gift.image_url} tint={C.skyTint} style={{ width: "100%", height: 120, borderRadius: 14 }} />
      <span className="t-sub clamp-2" style={{ minHeight: 36, padding: "0 4px" }}>
        {gift.title ?? "Gift idea"}
      </span>
      {price && (
        <span className="t-sub c-primary" style={{ fontWeight: 900, padding: "0 4px 4px" }}>
          {price}
        </span>
      )}
    </button>
  );
}
