// Port of the iOS WishlistStore (ios/Wishbone/Core/WishlistStore.swift).
// Every wishlist lives in this browser (localStorage). Lists the person shares also live on wishbone-api,
// which is the source of truth for them; the browser keeps a copy so they open instantly.
import { useSyncExternalStore } from "react";
import { APIError, Errors, Patch, api, errorMessage } from "./api";
import {
  Gift,
  ItemStatus,
  Occasion,
  WishItem,
  WishLogic,
  Wishlist,
  isOwner,
  isOwnedHere,
  normalizeItem,
  parseOccasion,
  uuid,
} from "./logic";

export type ToastKind = "success" | "info" | "error";
export interface Toast {
  id: string;
  text: string;
  kind: ToastKind;
}

const Keys = {
  lists: "wb.lists",
  claimName: "wb.claimName",
  shareToFeed: "wb.shareToFeed",
  listOrder: "wb.listOrder",
  sortOrder: "wb.sortOrder",
  photoRecheck: "wb.photoRecheck.v1",
};

function read<T>(key: string, fallback: T): T {
  try {
    const raw = localStorage.getItem(key);
    return raw == null ? fallback : (JSON.parse(raw) as T);
  } catch {
    return fallback;
  }
}
function write(key: string, value: unknown) {
  try {
    localStorage.setItem(key, JSON.stringify(value));
  } catch {
    /* storage full or blocked */
  }
}

function loadLists(): Wishlist[] {
  // eslint-disable-next-line @typescript-eslint/no-explicit-any -- older saves may lack fields
  const raw = read<any[]>(Keys.lists, []);
  if (!Array.isArray(raw)) return [];
  return raw
    .filter((l) => l && l.id)
    .map((l) => ({
      id: String(l.id),
      name: l.name || "My Wishlist",
      items: Array.isArray(l.items) ? l.items.map(normalizeItem) : [],
      createdAt: l.createdAt ?? new Date().toISOString(),
      updatedAt: l.updatedAt ?? l.createdAt ?? new Date().toISOString(),
      share: l.share ?? null,
      surpriseMode: !!l.surpriseMode,
      lastSynced: l.lastSynced ?? null,
      occasion: parseOccasion(l.occasion),
      notes: l.notes ?? "",
    }));
}

const now = () => new Date().toISOString();

export function cleanName(name: string) {
  const t = name.trim();
  return t ? t.slice(0, 60) : "My Wishlist";
}
export function cleanNotes(text: string) {
  return text.trim().slice(0, 1000);
}

interface State {
  lists: Wishlist[];
  gifts: Gift[];
  giftsEnabled: boolean;
  addingTo: Record<string, number>;
  toast: Toast | null;
  claimName: string;
  shareToFeed: boolean;
  listOrder: string[];
  recentlyRemoved: Wishlist | null;
}

class WishlistStore {
  private state: State;
  private listeners = new Set<() => void>();
  private pendingRemovals = new Map<string, ReturnType<typeof setTimeout>>();

  constructor() {
    this.state = {
      lists: loadLists(),
      gifts: [],
      giftsEnabled: true,
      addingTo: {},
      toast: null,
      claimName: read(Keys.claimName, ""),
      shareToFeed: read(Keys.shareToFeed, false),
      listOrder: read<string[]>(Keys.listOrder, []),
      recentlyRemoved: null,
    };
    // Another tab changed the lists: pick them up.
    if (typeof window !== "undefined") {
      window.addEventListener("storage", (e) => {
        if (e.key === Keys.lists) this.set({ lists: loadLists() });
      });
    }
  }

  subscribe = (fn: () => void) => {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  };
  get = () => this.state;

  private set(patch: Partial<State>) {
    this.state = { ...this.state, ...patch };
    this.listeners.forEach((l) => l());
  }

  // MARK: Settings

  setClaimName(name: string) {
    write(Keys.claimName, name);
    this.set({ claimName: name });
  }
  setShareToFeed(on: boolean) {
    write(Keys.shareToFeed, on);
    this.set({ shareToFeed: on });
  }

  // MARK: Reading

  list(id: string) {
    return this.state.lists.find((l) => l.id === id);
  }

  /** The order the person dragged their lists into. Lists not in it yet (new ones) come first, newest first. */
  sortedLists(): Wishlist[] {
    const { lists, listOrder } = this.state;
    const rank = new Map<string, number>();
    listOrder.forEach((id, i) => {
      if (!rank.has(id)) rank.set(id, i);
    });
    const unranked = lists
      .map((l, i) => ({ l, i }))
      .filter(({ l }) => !rank.has(l.id))
      .sort((a, b) => (a.l.createdAt === b.l.createdAt ? a.i - b.i : a.l.createdAt < b.l.createdAt ? 1 : -1))
      .map(({ l }) => l);
    const ranked = lists.filter((l) => rank.has(l.id)).sort((a, b) => rank.get(a.id)! - rank.get(b.id)!);
    return [...unranked, ...ranked];
  }

  /** Saves a new order for some of the lists (the ones on one tab). The others keep their places. */
  reorder(visible: string[]) {
    const full = this.sortedLists().map((l) => l.id);
    const moving = new Set(visible);
    let n = 0;
    for (let i = 0; i < full.length; i++) if (moving.has(full[i]) && n < visible.length) full[i] = visible[n++];
    write(Keys.listOrder, full);
    this.set({ listOrder: full });
  }

  addingCount(id: string) {
    return this.state.addingTo[id] ?? 0;
  }

  // MARK: Lists

  createList(name: string, occasion: Occasion = "general"): Wishlist {
    const list: Wishlist = {
      id: uuid(),
      name: cleanName(name),
      items: [],
      createdAt: now(),
      updatedAt: now(),
      share: null,
      surpriseMode: false,
      lastSynced: null,
      occasion,
      notes: "",
    };
    this.saveLists([list, ...this.state.lists]);
    return list;
  }

  /** Takes a list away at once, but waits before deleting the online copy so it can be undone. */
  removeList(id: string, undoMs = 6000) {
    const list = this.list(id);
    if (!list) return;
    const earlier = this.state.recentlyRemoved;
    if (earlier && earlier.id !== id) this.finishRemoval(earlier);
    this.saveLists(this.state.lists.filter((l) => l.id !== id));
    this.set({ recentlyRemoved: list });
    clearTimeout(this.pendingRemovals.get(id));
    this.pendingRemovals.set(
      id,
      setTimeout(() => this.finishRemoval(list), undoMs),
    );
  }

  undoRemove() {
    const list = this.state.recentlyRemoved;
    if (!list) return;
    clearTimeout(this.pendingRemovals.get(list.id));
    this.pendingRemovals.delete(list.id);
    this.set({ recentlyRemoved: null });
    if (!this.list(list.id)) this.saveLists([...this.state.lists, list]);
  }

  private finishRemoval(list: Wishlist) {
    clearTimeout(this.pendingRemovals.get(list.id));
    this.pendingRemovals.delete(list.id);
    if (this.state.recentlyRemoved?.id === list.id) this.set({ recentlyRemoved: null });
    // Deleting a list you shared also removes the online copy.
    if (list.share?.ownerToken) api.unshare(list.share.pin, list.share.ownerToken).catch(() => {});
  }

  async renameList(id: string, name: string) {
    const list = this.list(id);
    if (!list) return;
    const clean = cleanName(name);
    if (list.share) {
      if (!list.share.ownerToken) throw Errors.notOwner();
      await api.rename(list.share.pin, list.share.ownerToken, clean);
    }
    this.update(id, (l) => ({ ...l, name: clean }));
  }

  async setNotes(id: string, text: string) {
    const list = this.list(id);
    if (!list) return;
    const clean = cleanNotes(text);
    if (clean === list.notes) return;
    if (list.share) {
      if (!list.share.ownerToken) throw Errors.notOwner();
      await api.setNotes(list.share.pin, list.share.ownerToken, clean);
    }
    this.update(id, (l) => ({ ...l, notes: clean }));
  }

  setSurpriseMode(id: string, on: boolean) {
    this.update(id, (l) => ({ ...l, surpriseMode: on }), false);
  }

  // MARK: Items

  /** Adds a product from pasted text. Never loses the link: if it can't be read, it's saved with just its link. */
  async addItem(id: string, text: string): Promise<ItemStatus> {
    const url = WishLogic.extractURL(text);
    if (!url) throw Errors.invalidURL();
    const list = this.list(id);
    if (!list) throw Errors.notFound();
    this.bumpAdding(id, 1);
    try {
      if (list.share) {
        const env = await api.addItem(list.share.pin, url, this.state.shareToFeed);
        this.update(id, (l) => ({ ...l, items: [env.item, ...l.items.filter((i) => i.id !== env.item.id)] }));
        return env.item.status;
      }
      try {
        const env = await api.preview(url, this.state.shareToFeed);
        const item: WishItem = { ...env.item, id: uuid(), created_at: now() };
        this.update(id, (l) => ({ ...l, items: [item, ...l.items] }));
        return item.status;
      } catch (e) {
        if (!(e instanceof APIError && e.isNetwork)) throw e;
        const item = normalizeItem({ url, merchant: WishLogic.merchant(url), status: "partial" });
        this.update(id, (l) => ({ ...l, items: [item, ...l.items] }));
        return "partial";
      }
    } finally {
      this.bumpAdding(id, -1);
    }
  }

  private bumpAdding(id: string, by: number) {
    const next = { ...this.state.addingTo, [id]: Math.max(0, (this.state.addingTo[id] ?? 0) + by) };
    this.set({ addingTo: next });
  }

  existingLinks(id: string, urls: string[]): Set<string> {
    const list = this.list(id);
    if (!list) return new Set();
    const keys = new Set(list.items.map((i) => WishLogic.linkKey(i.url)));
    return new Set(urls.filter((u) => keys.has(WishLogic.linkKey(u))));
  }

  /** Imports many links, each as its own item, a few at a time. */
  async importLinks(
    urls: string[],
    id: string,
    onStart: (url: string) => void,
    onUpdate: (url: string, result: { ok: true; status: ItemStatus } | { ok: false; error: unknown }) => void,
    maxConcurrent = 3,
  ) {
    const queue = [...urls];
    const worker = async () => {
      for (let url = queue.shift(); url; url = queue.shift()) {
        onStart(url);
        try {
          const status = await this.addItem(id, url);
          onUpdate(url, { ok: true, status });
        } catch (error) {
          onUpdate(url, { ok: false, error });
        }
      }
    };
    await Promise.all(Array.from({ length: Math.max(1, maxConcurrent) }, worker));
  }

  /** Adds links, skipping ones the list already has. */
  async receive(urls: string[], id: string) {
    const already = this.existingLinks(id, urls);
    const fresh = urls.filter((u) => !already.has(u));
    let added = 0;
    await this.importLinks(fresh, id, () => {}, (_, r) => {
      if (r.ok) added++;
    });
    return { added, skipped: urls.length - fresh.length };
  }

  async deleteItem(itemId: string, id: string) {
    const list = this.list(id);
    if (!list) return;
    const backup = list.items;
    this.update(id, (l) => ({ ...l, items: l.items.filter((i) => i.id !== itemId) }));
    if (!list.share) return;
    try {
      await api.deleteItem(list.share.pin, itemId);
    } catch (e) {
      if (e instanceof APIError && e.code === "E_NOT_FOUND") return; // Already gone on the server.
      this.update(id, (l) => ({ ...l, items: backup }), false);
      throw e;
    }
  }

  async saveEdits(edited: WishItem, id: string) {
    const list = this.list(id);
    if (!list) return;
    if (list.share) {
      const env = await api.updateItem(list.share.pin, edited.id, Patch.edits(edited));
      this.replace(env.item, id);
    } else {
      this.replace({ ...edited, status: edited.title ? "full" : edited.status }, id);
    }
  }

  /** Uses a photo the person picked (null for no photo). Refresh won't replace it. */
  async setPhoto(url: string | null, itemId: string, id: string) {
    const list = this.list(id);
    if (!list) return;
    if (list.share) {
      const env = await api.updateItem(list.share.pin, itemId, Patch.photo(url));
      this.replace(env.item, id);
    } else {
      this.mapItem(id, itemId, (i) => ({ ...i, image_url: url, image_picked: true }));
    }
  }

  async setClaimed(claimed: boolean, itemId: string, id: string) {
    const list = this.list(id);
    if (!list) return;
    const name = this.state.claimName.trim();
    const by = claimed && name ? name.slice(0, 40) : null;
    if (list.share) {
      const env = await api.updateItem(list.share.pin, itemId, Patch.claim(claimed, by));
      this.replace(env.item, id);
    } else {
      this.mapItem(id, itemId, (i) => ({ ...i, claimed, claimed_by: by }));
    }
  }

  /** Reads the product page again. Returns whether anything new was found. */
  async refreshItem(itemId: string, id: string): Promise<boolean> {
    const list = this.list(id);
    const item = list?.items.find((i) => i.id === itemId);
    if (!list || !item) return false;
    if (list.share) {
      const env = await api.refreshItem(list.share.pin, itemId);
      this.replace(env.item, id);
      return env.updated ?? true;
    }
    const found = (await api.preview(item.url, false)).item;
    const merged: WishItem = { ...item };
    if (found.title) merged.title = found.title;
    if (found.brand) merged.brand = found.brand;
    if (found.price != null) merged.price = found.price;
    if (found.image_url && !item.image_picked) merged.image_url = found.image_url;
    if (found.affiliate_url) merged.affiliate_url = found.affiliate_url;
    if (found.merchant) merged.merchant = found.merchant;
    if (merged.title || merged.image_url) merged.status = "full";
    this.replace(merged, id);
    return !!(found.title || found.image_url || found.price != null);
  }

  /** Gifts saved before 1.7 may show another seller's photo. Looks each one up again, once. */
  async recheckFallbackPhotos(): Promise<number> {
    if (read(Keys.photoRecheck, false)) return 0;
    const todo = this.state.lists.flatMap((l) =>
      l.items.filter((i) => !i.image_picked && WishLogic.isShoppingThumb(i.image_url)).map((i) => [l.id, i] as const),
    );
    let changed = 0;
    let failed = false;
    for (const [listId, item] of todo) {
      const list = this.list(listId);
      if (!list || !list.items.some((i) => i.id === item.id)) continue;
      try {
        if (list.share) {
          const env = await api.refreshItem(list.share.pin, item.id, true);
          if (env.item.image_url !== item.image_url) changed++;
          this.replace(env.item, listId);
        } else {
          const found = (await api.preview(item.url, false)).item;
          const current = this.list(listId)?.items.find((i) => i.id === item.id);
          if (!current || current.image_picked) continue;
          if (found.image_url !== current.image_url) changed++;
          this.mapItem(listId, item.id, (i) => ({ ...i, image_url: found.image_url, title: i.title || found.title }), false);
        }
      } catch {
        failed = true;
      }
    }
    if (!failed) write(Keys.photoRecheck, true);
    return changed;
  }

  // MARK: Sharing (optional)

  async startSharing(id: string) {
    const list = this.list(id);
    if (!list || list.share) return;
    const env = await api.publish(list.name, list.notes, list.items);
    if (!env.ownerToken) throw Errors.unknown();
    this.update(id, (l) => ({
      ...l,
      share: { pin: env.list.pin, remoteID: env.list.id, ownerToken: env.ownerToken },
      items: env.items ?? l.items,
      lastSynced: now(),
    }));
  }

  /** Owner: deletes the online copy. The list stays in this browser. */
  async stopSharing(id: string) {
    const share = this.list(id)?.share;
    if (!share) return;
    if (!share.ownerToken) throw Errors.notOwner();
    try {
      await api.unshare(share.pin, share.ownerToken);
    } catch (e) {
      if (!(e instanceof APIError && e.code === "E_NOT_FOUND")) throw e;
    }
    this.update(id, (l) => ({ ...l, share: null }));
  }

  /** Opens a list someone shared. Returns the local id (reuses it if this browser already has that list). */
  async openShared(raw: string): Promise<string> {
    const pin = raw.replace(/\D/g, "");
    if (!WishLogic.isValidPin(pin)) throw Errors.invalidPin();
    const existing = this.state.lists.find((l) => l.share?.pin === pin);
    if (existing) {
      await this.sync(existing.id);
      return existing.id;
    }
    const env = await api.open(pin);
    const list: Wishlist = {
      id: uuid(),
      name: env.list.name || "Shared Wishlist",
      items: env.items ?? [],
      createdAt: now(),
      updatedAt: now(),
      share: { pin, remoteID: env.list.id, ownerToken: null },
      surpriseMode: false,
      lastSynced: now(),
      occasion: "general",
      notes: env.list.notes ?? "",
    };
    this.saveLists([list, ...this.state.lists]);
    return list.id;
  }

  /** Pulls the latest copy of a shared list. Quiet unless asked: used for live sync while a list is open. */
  async sync(id: string, quiet = true) {
    const share = this.list(id)?.share;
    if (!share) return;
    try {
      const env = await api.open(share.pin);
      const current = this.list(id);
      if (!current) return;
      const name = env.list.name || current.name;
      const items = env.items ?? current.items;
      // This browser writes the owner's note; everyone else takes the online one.
      const notes = isOwner(share) ? current.notes : env.list.notes ?? "";
      const changed = JSON.stringify(items) !== JSON.stringify(current.items) || name !== current.name || notes !== current.notes;
      this.update(id, (l) => (changed ? { ...l, name, items, notes, lastSynced: now() } : { ...l, lastSynced: now() }), false);
    } catch (e) {
      if (e instanceof APIError && e.code === "E_NOT_FOUND") {
        this.update(id, (l) => ({ ...l, share: null }), false);
        this.show("This list is no longer shared. Your copy stays in this browser.", "info");
      } else if (!quiet) {
        this.showError(e);
      }
    }
  }

  // MARK: Feed

  async loadGifts() {
    try {
      const env = await api.latestGifts();
      this.set({ giftsEnabled: env.enabled, gifts: env.gifts ?? [] });
    } catch {
      /* The feed is optional; keep what we have. */
    }
  }

  // MARK: Toasts

  show(text: string, kind: ToastKind = "info") {
    this.set({ toast: { id: uuid(), text, kind } });
  }
  showError(e: unknown) {
    this.show(errorMessage(e), "error");
  }
  clearToast(id?: string) {
    if (!id || this.state.toast?.id === id) this.set({ toast: null });
  }

  // MARK: Storage

  private replace(item: WishItem, id: string) {
    this.update(id, (l) => {
      const i = l.items.findIndex((x) => x.id === item.id);
      if (i < 0) return { ...l, items: [item, ...l.items] };
      const items = [...l.items];
      items[i] = item;
      return { ...l, items };
    });
  }

  private mapItem(id: string, itemId: string, fn: (i: WishItem) => WishItem, touch = true) {
    this.update(id, (l) => ({ ...l, items: l.items.map((i) => (i.id === itemId ? fn(i) : i)) }), touch);
  }

  private update(id: string, change: (l: Wishlist) => Wishlist, touch = true) {
    const lists = this.state.lists.map((l) => {
      if (l.id !== id) return l;
      const next = change(l);
      return touch ? { ...next, updatedAt: now() } : next;
    });
    this.saveLists(lists);
  }

  private saveLists(lists: Wishlist[]) {
    write(Keys.lists, lists);
    this.set({ lists });
  }
}

export const store = new WishlistStore();

export function useStore<T>(select: (s: State) => T): T {
  return useSyncExternalStore(store.subscribe, () => select(store.get()));
}

/** Re-renders whenever anything in the store changes. */
export function useWB() {
  return useSyncExternalStore(store.subscribe, store.get);
}

export const SortKey = Keys.sortOrder;
export { isOwnedHere };
