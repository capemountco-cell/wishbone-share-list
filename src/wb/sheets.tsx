// Web versions of ios/Wishbone/Views/Sheets.swift and ChooseListSheet (WishboneApp.swift).
import { useEffect, useRef, useState } from "react";
import { QRCodeCanvas } from "qrcode.react";
import { LucideIcon, BadgeCheck, Check, ChevronRight, Copy, Hash, Plus, RefreshCw, Share, Users } from "lucide-react";
import { errorMessage } from "./api";
import { OCCASION_CHOICES, OCCASION_LABEL, OCCASION_NAME, Occasion, PIN_LENGTH, WishLogic, isOwner } from "./logic";
import { store, useStore, useWB } from "./store";
import { C, Chunky, CloseButton, ConfirmSheet, NameModal, OCCASION_STYLE, OccasionBadge, Sheet, SheetHeader, Spinner, copyText } from "./ui";

const pad = { padding: "20px 20px 24px" };

// MARK: - Create

export function CreateListSheet({ onClose, onCreate }: { onClose: () => void; onCreate: (name: string, occasion: Occasion) => void }) {
  const [occasion, setOccasion] = useState<Occasion>("birthday");
  const [name, setName] = useState(OCCASION_NAME.birthday);
  const [edited, setEdited] = useState(false);
  return (
    <Sheet label="New wishlist" onClose={onClose}>
      <div style={{ ...pad, display: "flex", flexDirection: "column", gap: 18 }}>
        <div style={{ display: "flex", alignItems: "center" }}>
          <h2 className="t-title" style={{ margin: 0, flex: 1 }}>
            New wishlist
          </h2>
          <CloseButton onClick={onClose} />
        </div>
        <div className="t-headline">What's it for?</div>
        <div role="radiogroup" aria-label="What's it for?" style={{ display: "grid", gridTemplateColumns: "repeat(3, 1fr)", gap: 10 }}>
          {OCCASION_CHOICES.map((o) => {
            const on = o === occasion;
            const s = OCCASION_STYLE[o];
            return (
              <button
                key={o}
                role="radio"
                aria-checked={on}
                onClick={() => {
                  setOccasion(o);
                  if (!edited) setName(OCCASION_NAME[o]);
                }}
                style={{
                  minHeight: 100,
                  display: "flex",
                  flexDirection: "column",
                  alignItems: "center",
                  justifyContent: "center",
                  gap: 8,
                  background: "#fff",
                  borderRadius: 18,
                  border: `${on ? 3 : 2}px solid ${on ? s.ink : C.border}`,
                  boxShadow: `0 3px 0 ${on ? s.ink : C.edge}`,
                  marginBottom: 3,
                  transform: on ? "scale(1.03)" : "none",
                  transition: "transform .25s cubic-bezier(.3,1.6,.5,1)",
                }}
              >
                <OccasionBadge occasion={o} />
                <span className="t-sub">{OCCASION_LABEL[o]}</span>
              </button>
            );
          })}
        </div>
        <div>
          <label htmlFor="wb-new-name" className="t-headline" style={{ display: "block", marginBottom: 8 }}>
            Name
          </label>
          <div className="field">
            <input
              id="wb-new-name"
              value={name}
              placeholder="My wishlist"
              enterKeyHint="done"
              onChange={(e) => {
                setName(e.target.value);
                setEdited(true);
              }}
              onKeyDown={(e) => e.key === "Enter" && onCreate(name, occasion)}
            />
          </div>
        </div>
        <Chunky style={{ marginTop: 6 }} onClick={() => onCreate(name, occasion)}>
          Create wishlist
        </Chunky>
        <p className="t-sub c-muted" style={{ textAlign: "center", margin: 0, fontWeight: 700 }}>
          Saved in this browser. You can share it later.
        </p>
      </div>
    </Sheet>
  );
}


// MARK: - PIN

export function PinEntrySheet({ onClose, onOpened, initialPin = "" }: { onClose: () => void; onOpened: (id: string) => void; initialPin?: string }) {
  const [pin, setPin] = useState(initialPin);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const submit = async (value = pin) => {
    if (!WishLogic.isValidPin(value) || busy) return;
    setBusy(true);
    setError(null);
    try {
      const id = await store.openShared(value);
      onOpened(id);
    } catch (e) {
      setError(errorMessage(e));
      setPin("");
    } finally {
      setBusy(false);
    }
  };
  useEffect(() => {
    if (WishLogic.isValidPin(initialPin)) submit(initialPin);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  return (
    <Sheet label="Open a friend's list" onClose={onClose}>
      <div style={{ ...pad, display: "flex", flexDirection: "column", gap: 12 }}>
        <SheetHeader title="Open a friend's list" onClose={onClose} />
        <p className="t-body c-muted" style={{ margin: 0, fontWeight: 600 }}>
          Type the 6-digit PIN they sent you.
        </p>
        <div style={{ padding: "12px 0", display: "flex", justifyContent: "center" }}>
          <PinField pin={pin} onChange={setPin} onComplete={submit} />
        </div>
        {error && (
          <p className="t-sub" role="alert" style={{ color: C.danger, textAlign: "center", margin: 0 }}>
            {error}
          </p>
        )}
        <div style={{ display: "flex", gap: 12 }}>
          <Chunky variant="white" height={50} disabled={busy} onClick={onClose}>
            Cancel
          </Chunky>
          <Chunky height={50} disabled={pin.length !== PIN_LENGTH || busy} onClick={() => submit()}>
            {busy ? <Spinner /> : "Open list"}
          </Chunky>
        </div>
      </div>
    </Sheet>
  );
}

/** Six masked boxes over a hidden number field. */
export function PinField({ pin, onChange, onComplete }: { pin: string; onChange: (p: string) => void; onComplete: (p: string) => void }) {
  const input = useRef<HTMLInputElement>(null);
  const [focused, setFocused] = useState(false);
  useEffect(() => input.current?.focus(), []);
  return (
    <div style={{ position: "relative", cursor: "text" }} onClick={() => input.current?.focus()}>
      <input
        ref={input}
        aria-label="PIN"
        inputMode="numeric"
        autoComplete="one-time-code"
        pattern="[0-9]*"
        value={pin}
        onFocus={() => setFocused(true)}
        onBlur={() => setFocused(false)}
        onChange={(e) => {
          const digits = e.target.value.replace(/\D/g, "").slice(0, PIN_LENGTH);
          onChange(digits);
          if (digits.length === PIN_LENGTH) onComplete(digits);
        }}
        style={{ position: "absolute", inset: 0, opacity: 0.01, fontSize: 16, caretColor: "transparent", color: "transparent", border: 0 }}
      />
      <div style={{ display: "flex", gap: 8 }} aria-hidden>
        {Array.from({ length: PIN_LENGTH }, (_, i) => {
          const filled = i < pin.length;
          const current = focused && i === pin.length;
          return (
            <div
              key={i}
              style={{
                width: 46,
                height: 56,
                borderRadius: 14,
                border: `${current ? 3 : 2}px solid ${current ? C.primary : C.edge}`,
                background: filled ? C.pinkTint : C.bg,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                transform: current ? "scale(1.06)" : "none",
                transition: "transform .25s cubic-bezier(.3,1.6,.5,1)",
              }}
            >
              <span style={{ width: 12, height: 12, borderRadius: 6, background: C.text, opacity: filled ? 1 : 0 }} />
            </div>
          );
        })}
      </div>
    </div>
  );
}

// MARK: - Share

export function ShareListSheet({ listID, onClose }: { listID: string; onClose: () => void }) {
  const list = useStore((s) => s.lists.find((l) => l.id === listID));
  const [busy, setBusy] = useState(false);
  const [confirmStop, setConfirmStop] = useState(false);
  const [copied, setCopied] = useState<string | null>(null);

  const start = async () => {
    setBusy(true);
    try {
      await store.startSharing(listID);
    } catch (e) {
      store.showError(e);
    } finally {
      setBusy(false);
    }
  };
  const stop = async () => {
    setConfirmStop(false);
    setBusy(true);
    try {
      await store.stopSharing(listID);
      store.show("Sharing stopped. The list is only in this browser now.", "success");
    } catch (e) {
      store.showError(e);
    } finally {
      setBusy(false);
    }
  };
  const copy = async (value: string, what: string) => {
    await copyText(value);
    setCopied(what);
    store.show(`${what} copied`, "success");
  };

  const share = list?.share;
  const link = share ? WishLogic.shareURL(share.pin) : "";
  const fieldBox = {
    background: C.bg,
    border: `2px solid ${C.edge}`,
    borderRadius: 18,
    minHeight: 48,
    display: "flex",
    alignItems: "center",
  } as const;
  const copyBtn = (value: string, what: string, label?: string) => (
    <button
      onClick={() => copy(value, what)}
      aria-label={`Copy ${what}`}
      className="t-sub press"
      style={{
        color: C.primaryInk,
        minWidth: 48,
        minHeight: 48,
        padding: label ? "0 14px" : 0,
        border: `2px solid ${C.edge}`,
        borderRadius: 18,
        display: "inline-flex",
        alignItems: "center",
        justifyContent: "center",
        gap: 6,
        flex: "none",
      }}
    >
      {copied === what ? <Check size={18} strokeWidth={3} /> : <Copy size={18} strokeWidth={2.6} />}
      {label}
    </button>
  );

  return (
    <Sheet label="Share your wishlist" onClose={onClose}>
      <div style={{ ...pad, paddingTop: 24, display: "flex", flexDirection: "column", gap: 16 }}>
        <SheetHeader title="Share your wishlist" onClose={onClose} />
        {list && !share && (
          <>
            <p className="t-body" style={{ margin: 0, fontWeight: 600 }}>
              "{list.name}" is saved only in this browser. Sharing is optional.
            </p>
            <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
              {([
                [Hash, "Get a 6-digit PIN and QR code for family and friends"],
                [BadgeCheck, "They can claim gifts, so nobody buys the same thing twice"],
                [RefreshCw, "Changes sync live to everyone with the PIN, on the web or in the iPhone app"],
              ] as [LucideIcon, string][]).map(([Icon, text]) => (
                <div key={text} style={{ display: "flex", gap: 12, alignItems: "flex-start" }}>
                  <Icon size={20} color={C.primaryInk} style={{ flex: "none", width: 26 }} />
                  <span className="t-sub" style={{ fontWeight: 600 }}>
                    {text}
                  </span>
                </div>
              ))}
            </div>
            <Chunky style={{ marginTop: 4 }} disabled={busy} onClick={start}>
              {busy ? (
                <Spinner />
              ) : (
                <>
                  <Users size={20} strokeWidth={2.6} fill="currentColor" /> Turn on sharing
                </>
              )}
            </Chunky>
            <p className="t-foot c-muted" style={{ margin: 0, fontWeight: 600 }}>
              You can stop sharing any time. That deletes the online copy.
            </p>
          </>
        )}
        {list && share && (
          <>
            <p className="t-sub c-muted" style={{ margin: 0, fontWeight: 600 }}>
              {isOwner(share) ? "Anyone with this PIN or QR code can view your wishlist" : "This list was shared with you"}
            </p>
            <div style={{ background: C.bg, borderRadius: 16, padding: 24, display: "flex", justifyContent: "center" }}>
              <QRCodeCanvas value={link} size={200} level="H" fgColor={C.text} bgColor="#FFFFFF" marginSize={2} aria-label="QR code for this wishlist" role="img" />
            </div>
            <div style={{ display: "flex", gap: 8 }}>
              <div className="t-sub clamp-1" style={{ ...fieldBox, flex: 1, minWidth: 0, padding: "0 12px", fontWeight: 600, userSelect: "all" }}>
                {link}
              </div>
              {copyBtn(link, "Link")}
            </div>
            <div>
              <div className="t-sub" style={{ marginBottom: 8 }}>
                PIN
              </div>
              <div style={{ display: "flex", gap: 8 }}>
                <div className="t-title2" style={{ ...fieldBox, flex: 1, justifyContent: "center", letterSpacing: 4, userSelect: "all" }}>
                  {share.pin}
                </div>
                {copyBtn(share.pin, "PIN", "Copy PIN")}
              </div>
            </div>
            <Chunky
              variant="blue"
              height={56}
              style={{ marginTop: 4 }}
              onClick={async () => {
                const text = WishLogic.shareMessage(list.name, share.pin);
                if (navigator.share) {
                  try {
                    await navigator.share({ text });
                    return;
                  } catch (e) {
                    if ((e as Error)?.name === "AbortError") return;
                  }
                }
                await copyText(text);
                store.show("Invite copied. Paste it into a message.", "success");
              }}
            >
              <Share size={20} strokeWidth={2.6} /> Send invite
            </Chunky>
            {isOwner(share) && (
              <button
                className="t-body"
                disabled={busy}
                onClick={() => setConfirmStop(true)}
                style={{ color: C.danger, minHeight: 48, fontWeight: 800 }}
              >
                {busy ? <Spinner /> : "Stop Sharing"}
              </button>
            )}
          </>
        )}
      </div>
      {confirmStop && (
        <ConfirmSheet
          title="Stop sharing this list?"
          message="The PIN stops working and the online copy is deleted. Your list stays in this browser."
          actions={[{ label: "Stop Sharing", destructive: true, onClick: stop }]}
          onCancel={() => setConfirmStop(false)}
        />
      )}
    </Sheet>
  );
}

// MARK: - Settings

export function SettingsSheet({ onClose, onOpenList }: { onClose: () => void; onOpenList: (id: string) => void }) {
  const s = useWB();
  const [showPin, setShowPin] = useState(false);
  const section = (header: string, body: React.ReactNode, footer?: string) => (
    <section style={{ marginBottom: 26 }}>
      <h3 className="t-foot" style={{ margin: "0 16px 6px", color: C.muted, fontWeight: 600, textTransform: "uppercase", letterSpacing: 0.2 }}>
        {header}
      </h3>
      <div style={{ background: "#fff", borderRadius: 12, overflow: "hidden" }}>{body}</div>
      {footer && (
        <p className="t-foot" style={{ margin: "6px 16px 0", color: C.muted, fontWeight: 500 }}>
          {footer}
        </p>
      )}
    </section>
  );
  const row = (label: string, value: React.ReactNode, last = false) => (
    <div style={{ display: "flex", alignItems: "center", minHeight: 46, padding: "0 16px", borderBottom: last ? 0 : `1px solid ${C.border}`, fontSize: 17, fontWeight: 500 }}>
      <span style={{ flex: 1 }}>{label}</span>
      <span style={{ color: C.muted }}>{value}</span>
    </div>
  );
  return (
    <Sheet label="Settings" onClose={onClose} paper>
      <div style={{ position: "sticky", top: 0, background: C.bg, display: "flex", alignItems: "center", justifyContent: "center", minHeight: 52, zIndex: 1 }}>
        <span style={{ fontSize: 17, fontWeight: 700 }}>Settings</span>
        <button onClick={onClose} style={{ position: "absolute", right: 16, color: C.primary, fontSize: 17, fontWeight: 700, minHeight: 44 }}>
          Done
        </button>
      </div>
      <div style={{ padding: "12px 16px 24px" }}>
        {section(
          "Shared lists",
          <button onClick={() => setShowPin(true)} style={{ display: "flex", alignItems: "center", gap: 12, minHeight: 46, padding: "0 16px", width: "100%", color: C.primary, fontSize: 17, fontWeight: 500 }}>
            <Hash size={20} /> Open a Shared List
          </button>,
          "Someone shared a Wishbone list with you? Enter their 6-digit PIN. To share one of your lists, open it and tap Share.",
        )}
        {section(
          "Gift claims",
          <input
            aria-label="Your name"
            placeholder="Your name"
            autoComplete="given-name"
            value={s.claimName}
            onChange={(e) => store.setClaimName(e.target.value)}
            style={{ width: "100%", minHeight: 46, padding: "0 16px", border: 0, outline: 0, fontSize: 17, fontWeight: 500 }}
          />,
          "Shown on gifts you claim on shared lists, so others know it's taken. Optional.",
        )}
        {section(
          "Privacy",
          <label style={{ display: "flex", alignItems: "center", minHeight: 50, padding: "0 16px", fontSize: 17, fontWeight: 500, gap: 12, cursor: "pointer" }}>
            <span style={{ flex: 1 }}>Add my finds to Latest Gift Ideas</span>
            <Switch on={s.shareToFeed} onChange={(on) => store.setShareToFeed(on)} label="Add my finds to Latest Gift Ideas" />
          </label>,
          "Wishbone has no accounts. Your wishlists are saved only in this browser unless you turn on sharing for a list. When this switch is on, products you add (never your list, name or PIN) appear in the public Latest Gift Ideas feed.",
        )}
        {section(
          "About",
          <>
            {row("Wishlists in this browser", s.lists.length)}
            {row("Shared lists", s.lists.filter((l) => l.share).length)}
            {row("Version", "Web 1.7.6", true)}
          </>,
        )}
      </div>
      {showPin && (
        <PinEntrySheet
          onClose={() => setShowPin(false)}
          onOpened={(id) => {
            setShowPin(false);
            onOpenList(id);
          }}
        />
      )}
    </Sheet>
  );
}

export function Switch({ on, onChange, label }: { on: boolean; onChange: (on: boolean) => void; label: string }) {
  return (
    <button
      role="switch"
      aria-checked={on}
      aria-label={label}
      onClick={(e) => {
        e.preventDefault();
        onChange(!on);
      }}
      style={{ width: 51, height: 31, borderRadius: 16, background: on ? C.primary : "#E9E9EA", position: "relative", transition: "background .2s", flex: "none" }}
    >
      <span
        style={{
          position: "absolute",
          top: 2,
          left: on ? 22 : 2,
          width: 27,
          height: 27,
          borderRadius: 14,
          background: "#fff",
          boxShadow: "0 3px 8px rgba(0,0,0,.15)",
          transition: "left .2s",
        }}
      />
    </button>
  );
}

// MARK: - Choose a list

/** "Add it to…" for copied links. */
export function ChooseListSheet({ count, onPick, onClose }: { count: number; onPick: (id: string) => void; onClose: () => void }) {
  useWB();
  const lists = store.sortedLists();
  const [creating, setCreating] = useState(false);
  return (
    <Sheet label="Add it to…" onClose={onClose} paper>
      <div style={{ ...pad, display: "flex", flexDirection: "column", gap: 12 }}>
        <SheetHeader title="Add it to…" subtitle={count === 1 ? "1 link ready to save" : `${count} links ready to save`} onClose={onClose} />
        {lists.map((l) => (
          <button key={l.id} className="wb-card press" onClick={() => onPick(l.id)} style={{ display: "flex", alignItems: "center", gap: 12, padding: 12, minHeight: 64, borderRadius: 18 }}>
            <OccasionBadge occasion={l.occasion} size={44} />
            <span style={{ flex: 1, minWidth: 0 }}>
              <span className="t-headline clamp-1" style={{ display: "block" }}>
                {l.name}
              </span>
              <span className="t-foot c-muted">{l.items.length === 1 ? "1 gift" : `${l.items.length} gifts`}</span>
            </span>
            <ChevronRight size={18} strokeWidth={3} color={C.muted} />
          </button>
        ))}
        <Chunky style={{ marginTop: 6 }} onClick={() => setCreating(true)}>
          <Plus size={20} strokeWidth={3} /> New wishlist
        </Chunky>
      </div>
      {creating && (
        <NameModal
          title="New wishlist"
          icon={Plus}
          placeholder="My wishlist"
          confirmTitle="Create"
          onClose={() => setCreating(false)}
          onSave={(name) => onPick(store.createList(name).id)}
        />
      )}
    </Sheet>
  );
}
