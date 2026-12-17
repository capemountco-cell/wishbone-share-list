// Web version of ios/Wishbone/Views/ListView.swift.
import { useEffect, useRef, useState } from "react";
import { useNavigate, useParams } from "react-router-dom";
import { Check, ChevronLeft, CopyPlus, EyeOff, Gift as GiftIcon, Link2, Lock, MoreHorizontal, Pencil, Share, StickyNote, Trash2, Users } from "lucide-react";
import { SORT_CHIP, SORT_LABEL, SORT_ORDERS, SortOrder, WishItem, WishLogic, Wishlist, isOwnedHere, isShared, showsClaims } from "./logic";
import { SortKey, store, useStore } from "./store";
import { C, Chunky, ConfirmSheet, IconBadge, Menu, NameModal, OccasionBadge, Spinner, readClipboard } from "./ui";
import { AddingCard, BatchImportSheet, EditItemSheet, ItemDetailSheet, ProductCard } from "./items";
import { ShareListSheet } from "./sheets";

function useSort(): [SortOrder, (s: SortOrder) => void] {
  const [sort, setSort] = useState<SortOrder>(() => {
    const v = localStorage.getItem(SortKey);
    return SORT_ORDERS.includes(v as SortOrder) ? (v as SortOrder) : "priceHighToLow";
  });
  return [sort, (s) => (localStorage.setItem(SortKey, s), setSort(s))];
}

export default function ListScreen() {
  const { id = "" } = useParams();
  const navigate = useNavigate();
  const list = useStore((s) => s.lists.find((l) => l.id === id));
  const adding = useStore((s) => s.addingTo[id] ?? 0);
  const claimName = useStore((s) => s.claimName);
  const [sort, setSort] = useSort();

  const [input, setInput] = useState("");
  const [showShare, setShowShare] = useState(false);
  const [renaming, setRenaming] = useState(false);
  const [editingNote, setEditingNote] = useState(false);
  const [editing, setEditing] = useState<WishItem | null>(null);
  const [selected, setSelected] = useState<string | null>(null);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [claimTarget, setClaimTarget] = useState<WishItem | null>(null);
  const [importDraft, setImportDraft] = useState<string | null>(null);
  const inputRef = useRef<HTMLInputElement>(null);

  const goHome = () => (window.history.state?.idx > 0 ? navigate(-1) : navigate("/", { replace: true }));

  // Live sync for shared lists, while the page is in view.
  const shared = !!list?.share;
  useEffect(() => {
    if (!shared) return;
    let timer: ReturnType<typeof setTimeout>;
    let stopped = false;
    const tick = async () => {
      if (stopped) return;
      if (document.visibilityState === "visible") await store.sync(id);
      timer = setTimeout(tick, 8000);
    };
    tick();
    const onVisible = () => document.visibilityState === "visible" && store.sync(id);
    document.addEventListener("visibilitychange", onVisible);
    return () => {
      stopped = true;
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", onVisible);
    };
  }, [id, shared]);

  useEffect(() => {
    if (list) document.title = `${list.name} · Wishbone`;
    return () => {
      document.title = "Wishbone";
    };
  }, [list?.name]);

  if (!list) {
    return (
      <div className="wb" style={{ display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 12, padding: 24, textAlign: "center" }}>
        <IconBadge icon={GiftIcon} tint={C.sunken} ink={C.muted} size={72} />
        <h1 className="t-title2" style={{ margin: 0 }}>
          This list is gone
        </h1>
        <p className="t-body c-muted" style={{ margin: 0, fontWeight: 600 }}>
          It was deleted from this browser.
        </p>
        <Chunky full={false} onClick={() => navigate("/", { replace: true })}>
          Go to my wishlists
        </Chunky>
      </div>
    );
  }

  const owned = isOwnedHere(list);
  const claims = showsClaims(list);
  const totals = WishLogic.totals(list.items);
  const count = list.items.length;

  // MARK: Actions

  const addText = async (text: string, restore = false) => {
    try {
      const status = await store.addItem(id, text);
      store.show(status === "full" ? "Added to your list" : "Link saved. Tap it to add the details.", status === "full" ? "success" : "info");
    } catch (e) {
      if (restore) setInput(text);
      store.showError(e);
    }
  };
  /** One link is added right away; several open the import sheet so each becomes its own item. */
  const addOrImport = (text: string, restore = false) => {
    if (WishLogic.extractURLs(text).length > 1) setImportDraft(text);
    else addText(text, restore);
  };
  const add = () => {
    const text = input;
    if (!text.trim()) return;
    setInput("");
    inputRef.current?.blur();
    addOrImport(text, true);
  };
  const pasteAndAdd = async () => {
    const text = await readClipboard();
    if (text == null) {
      inputRef.current?.focus();
      store.show("Paste the link into the box, then tap Add.", "info");
      return;
    }
    if (!text.trim()) {
      store.show("Copy a product link first, then tap Paste.", "info");
      return;
    }
    addOrImport(text);
  };

  const setClaimed = async (claimed: boolean, item: WishItem) => {
    try {
      await store.setClaimed(claimed, item.id, id);
    } catch (e) {
      store.showError(e);
    }
  };
  const toggleClaim = (item: WishItem) => {
    if (item.claimed) setClaimed(false, item);
    else if (!claimName && isShared(list)) setClaimTarget(item);
    else setClaimed(true, item);
  };

  const deleteList = () => {
    setConfirmDelete(false);
    store.removeList(id);
    navigate("/", { replace: true });
  };

  const sorted = WishLogic.sorted(list.items, sort);

  return (
    <div className="wb" style={{ paddingBottom: "calc(96px + env(safe-area-inset-bottom))" }}>
      {/* Navigation bar */}
      <header style={{ position: "sticky", top: 0, zIndex: 20, background: C.bg, paddingTop: "env(safe-area-inset-top)" }}>
        <div className="wb-page" style={{ display: "flex", alignItems: "center", gap: 4, minHeight: 52, padding: "0 8px" }}>
          <button onClick={goHome} aria-label="Back to my wishlists" style={{ minWidth: 44, minHeight: 44, display: "flex", alignItems: "center", color: C.text }}>
            <ChevronLeft size={30} strokeWidth={2.6} />
          </button>
          <h1 className="clamp-1" style={{ flex: 1, textAlign: "center", fontSize: 17, fontWeight: 800, margin: 0 }}>
            {list.name}
          </h1>
          <Menu
            label="List options"
            trigger={
              <span style={{ width: 44, height: 44, display: "flex", alignItems: "center", justifyContent: "center" }}>
                <span style={{ width: 40, height: 40, borderRadius: 20, background: "#fff", border: `2px solid ${C.border}`, display: "flex", alignItems: "center", justifyContent: "center" }}>
                  <MoreHorizontal size={20} strokeWidth={3} color={C.text} />
                </span>
              </span>
            }
          >
            {(close) => (
              <>
                {owned && (
                  <>
                    <button role="menuitem" onClick={() => (close(), setRenaming(true))}>
                      Rename <Pencil size={18} />
                    </button>
                    <button
                      role="menuitemcheckbox"
                      aria-checked={list.surpriseMode}
                      onClick={() => {
                        close();
                        const on = !list.surpriseMode;
                        store.setSurpriseMode(id, on);
                        store.show(on ? "Surprise mode on: gifts friends are buying stay hidden from you" : "Surprise mode off: you'll see which gifts are claimed", "info");
                      }}
                    >
                      <span style={{ display: "flex", alignItems: "center", gap: 8 }}>
                        <span style={{ width: 16 }}>{list.surpriseMode && <Check size={16} strokeWidth={3} />}</span>
                        Surprise mode
                      </span>
                      <EyeOff size={18} />
                    </button>
                    <hr />
                  </>
                )}
                <button role="menuitem" style={{ color: C.danger }} onClick={() => (close(), setConfirmDelete(true))}>
                  {owned ? "Delete list" : "Remove from this browser"} <Trash2 size={18} />
                </button>
              </>
            )}
          </Menu>
        </div>
      </header>

      <main className="wb-page" style={{ padding: "8px 16px 24px", display: "flex", flexDirection: "column", gap: 16 }}>
        {/* Summary */}
        <section className="wb-card" style={{ padding: 16, display: "flex", flexDirection: "column", gap: 14 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
            <OccasionBadge occasion={list.occasion} size={56} />
            <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
              <span className="t-title">{WishLogic.formatTotal(totals.total)}</span>
              <span className="t-sub c-muted" style={{ fontWeight: 700 }}>
                {count === 1 ? "1 gift" : `${count} gifts`}
              </span>
              {claims && totals.claimedCount > 0 && (
                <span className="t-foot" style={{ color: C.success }}>
                  {totals.claimedCount} claimed · {WishLogic.formatTotal(totals.remaining)} to go
                </span>
              )}
            </div>
          </div>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 10 }}>
            <Chunky variant="blue" height={50} style={{ flex: "1 1 180px" }} onClick={() => setShowShare(true)}>
              <Share size={19} strokeWidth={2.6} /> {isShared(list) ? "Sharing" : "Share list"}
            </Chunky>
            <Chunky variant="white" height={50} style={{ flex: "1 1 180px" }} onClick={() => setImportDraft("")}>
              <CopyPlus size={19} strokeWidth={2.6} /> Add many
            </Chunky>
          </div>
          <span className="t-foot c-muted" style={{ display: "flex", alignItems: "center", gap: 6 }}>
            {list.share ? <Users size={14} fill={C.muted} /> : <Lock size={14} />}
            {list.share ? (
              <span aria-label={`Shared. PIN ${list.share.pin.split("").join(" ")}`}>Shared · PIN {list.share.pin}</span>
            ) : (
              "Private: only in this browser until you share it"
            )}
          </span>
          {list.surpriseMode && owned && (
            <span className="t-foot" style={{ color: C.grapeInk, display: "flex", alignItems: "center", gap: 6 }}>
              <EyeOff size={14} /> Surprise mode: you won't see which gifts friends are buying
            </span>
          )}
        </section>

        <NoteCard list={list} onEdit={() => setEditingNote(true)} />

        {count > 0 && (
          <div className="hscroll" role="radiogroup" aria-label="Sort" style={{ gap: 8, padding: "2px 0" }}>
            {SORT_ORDERS.map((o) => (
              <button key={o} role="radio" aria-checked={o === sort} aria-label={`Sort: ${SORT_LABEL[o]}`} className={`chip${o === sort ? " on" : ""}`} onClick={() => setSort(o)}>
                {SORT_CHIP[o]}
              </button>
            ))}
          </div>
        )}

        {count === 0 && !adding ? (
          <div className="wb-card" style={{ padding: "32px 20px", display: "flex", flexDirection: "column", alignItems: "center", gap: 10, textAlign: "center" }}>
            <div style={{ marginBottom: 4 }}>
              <IconBadge icon={GiftIcon} tint={C.pinkTint} ink={C.pinkInk} size={72} />
            </div>
            <h2 className="t-title3" style={{ margin: 0 }}>
              Nothing here yet
            </h2>
            <p className="t-sub c-muted" style={{ margin: 0, fontWeight: 600 }}>
              Copy a product link from any shop, then tap Paste below. Copy a whole page of links and we'll add each one.
            </p>
            <p className="t-foot" style={{ margin: "2px 0 0", color: C.outline }}>
              On iPhone, the Wishbone app also adds links straight from Safari's Share button.
            </p>
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 14 }}>
            {Array.from({ length: Math.min(adding, 4) }, (_, i) => (
              <AddingCard key={`adding-${i}`} />
            ))}
            {sorted.map((item) => (
              <ProductCard key={item.id} item={item} showsClaims={claims} onTap={() => setSelected(item.id)} />
            ))}
          </div>
        )}
      </main>

      {/* Bottom bar: a link field and a chunky Paste / Add button */}
      <div style={{ position: "fixed", left: 0, right: 0, bottom: 0, zIndex: 20, background: C.bg, borderTop: `2px solid ${C.border}`, paddingBottom: "env(safe-area-inset-bottom)" }}>
        <form
          className="wb-page"
          onSubmit={(e) => {
            e.preventDefault();
            if (input.trim()) add();
            else pasteAndAdd();
          }}
          style={{ display: "flex", alignItems: "flex-start", gap: 10, padding: "10px 16px 6px" }}
        >
          <label className="field" style={{ flex: 1, minWidth: 0, minHeight: 52, background: "#fff", gap: 8, padding: "0 14px" }}>
            <Link2 size={17} strokeWidth={2.6} color={C.muted} aria-hidden style={{ flex: "none" }} />
            <input
              ref={inputRef}
              type="url"
              inputMode="url"
              autoCapitalize="none"
              autoCorrect="off"
              spellCheck={false}
              enterKeyHint="go"
              placeholder="Paste a product link"
              aria-label="Product link"
              value={input}
              disabled={adding > 0}
              onChange={(e) => setInput(e.target.value)}
              onPaste={(e) => {
                // Pasting several links opens Add many, like the app.
                const text = e.clipboardData.getData("text");
                if (WishLogic.extractURLs(text).length > 1) {
                  e.preventDefault();
                  setImportDraft(text);
                }
              }}
            />
          </label>
          <Chunky type="submit" full={false} height={52} disabled={adding > 0} aria-label={adding ? "Adding" : input.trim() ? "Add link" : "Paste link"} style={{ minWidth: 92 }}>
            {adding ? <Spinner /> : input.trim() ? "Add" : "Paste"}
          </Chunky>
        </form>
      </div>

      {showShare && <ShareListSheet listID={id} onClose={() => setShowShare(false)} />}
      {importDraft != null && <BatchImportSheet listID={id} text={importDraft} onClose={() => setImportDraft(null)} />}
      {selected && (
        <ItemDetailSheet
          listID={id}
          itemID={selected}
          onClose={() => setSelected(null)}
          onClaim={toggleClaim}
          onEdit={(item) => {
            setSelected(null);
            setEditing(item);
          }}
        />
      )}
      {editing && (
        <EditItemSheet
          item={editing}
          onClose={() => setEditing(null)}
          onSave={async (edited) => {
            try {
              await store.saveEdits(edited, id);
              store.show("Saved", "success");
            } catch (e) {
              store.showError(e);
            }
          }}
        />
      )}
      {editingNote && (
        <NameModal
          title="Note"
          icon={StickyNote}
          placeholder="Shoe size 7.5, ring size 6…"
          initial={list.notes}
          fieldLabel="Sizes, colours, anything worth knowing"
          multiline
          allowEmpty
          footnote="Friends see this note when you share the list."
          badgeTint={C.sunTint}
          badgeInk={C.sunInk}
          onClose={() => setEditingNote(false)}
          onSave={async (text) => {
            try {
              await store.setNotes(id, text);
            } catch (e) {
              store.showError(e);
            }
          }}
        />
      )}
      {renaming && (
        <NameModal
          title="Rename list"
          icon={Pencil}
          placeholder="List name"
          initial={list.name}
          onClose={() => setRenaming(false)}
          onSave={async (name) => {
            try {
              await store.renameList(id, name);
            } catch (e) {
              store.showError(e);
            }
          }}
        />
      )}
      {claimTarget && (
        <NameModal
          title="I'm buying it"
          icon={Check}
          placeholder="Your name (optional)"
          confirmTitle="I'm buying it"
          fieldLabel="Your name (optional)"
          allowEmpty
          footnote="Others with this list will see it's taken, so nobody buys it twice."
          badgeTint={C.mintTint}
          badgeInk={C.mintInk}
          onClose={() => setClaimTarget(null)}
          onSave={(name) => {
            store.setClaimName(name);
            setClaimed(true, claimTarget);
          }}
        />
      )}
      {confirmDelete && (
        <ConfirmSheet
          title={`Delete "${list.name}"?`}
          message={list.share?.ownerToken ? "This removes the list from this browser and from everyone you shared it with." : "This removes the list from this browser."}
          actions={[{ label: list.share?.ownerToken ? "Delete and stop sharing" : owned ? "Delete" : "Remove", destructive: true, onClick: deleteList }]}
          onCancel={() => setConfirmDelete(false)}
        />
      )}
    </div>
  );
}

/** A small sticky under the summary for things that aren't gifts (sizes, colours). Only the owner can edit it. */
function NoteCard({ list, onEdit }: { list: Wishlist; onEdit: () => void }) {
  const editable = isOwnedHere(list);
  if (list.notes) {
    const card = (
      <div style={{ display: "flex", alignItems: "flex-start", gap: 10, padding: "12px 8px 12px 14px", background: "#FFF6D6", border: "2px solid #F3DE9A", borderRadius: 18, width: "100%", textAlign: "left" }}>
        <StickyNote size={17} strokeWidth={2.6} color={C.sunInk} style={{ flex: "none", marginTop: 2 }} aria-hidden />
        <span style={{ flex: 1, minWidth: 0 }}>
          <span className="t-foot" style={{ color: C.sunInk, fontWeight: 900, display: "block" }}>
            Note
          </span>
          <span className="t-body" style={{ fontWeight: 800, whiteSpace: "pre-wrap", wordBreak: "break-word" }}>
            {list.notes}
          </span>
        </span>
        {editable && (
          <span aria-hidden style={{ width: 32, height: 32, display: "flex", alignItems: "center", justifyContent: "center", color: C.sunInk }}>
            <Pencil size={16} strokeWidth={2.6} />
          </span>
        )}
      </div>
    );
    return editable ? (
      <button className="press" onClick={onEdit} title="Edit the note" style={{ width: "100%" }}>
        {card}
      </button>
    ) : (
      card
    );
  }
  if (!editable) return null;
  return (
    <button
      onClick={onEdit}
      className="t-sub"
      style={{ minHeight: 48, border: "2px dashed #E5D9B3", borderRadius: 16, color: C.sunInk, fontWeight: 900, display: "flex", alignItems: "center", justifyContent: "center", gap: 8 }}
    >
      <StickyNote size={17} strokeWidth={2.6} /> Add a note: sizes, colours, anything
    </button>
  );
}
