// Talks to wishbone-api, the same server the iOS app uses (ios/Wishbone/Core/APIClient.swift).
import { Gift, WishItem, normalizeItem } from "./logic";

export const API_URL = "https://qxicmbqqyedtggaowvrr.supabase.co/functions/v1/wishbone-api";
/** Supabase *publishable* key: meant to ship in apps. All data goes through wishbone-api, which holds the real keys. */
export const PUBLISHABLE_KEY = "sb_publishable_2DraoIRP7pOVEWa6syJeFQ_iA6qyw5M";

export class APIError extends Error {
  constructor(public code: string, message: string) {
    super(message);
  }
  get isNetwork() {
    return this.code === "E_OFFLINE" || this.code === "E_TIMEOUT";
  }
}

export const Errors = {
  offline: () => new APIError("E_OFFLINE", "You're offline. Check your connection and try again."),
  timeout: () => new APIError("E_TIMEOUT", "That took too long. Try again."),
  invalidURL: () => new APIError("E_URL_INVALID", "That doesn't look like a product link."),
  invalidPin: () => new APIError("E_PIN_INVALID", "A PIN has 6 digits."),
  notFound: () => new APIError("E_NOT_FOUND", "No wishlist has that PIN."),
  notOwner: () => new APIError("E_NOT_OWNER", "Only the person who shared this list can do that."),
  unknown: () => new APIError("E_UNKNOWN", "Couldn't do that right now. Try again."),
};

export function errorMessage(e: unknown): string {
  return e instanceof APIError ? e.message : Errors.unknown().message;
}

export interface RemoteList {
  id: string;
  pin: string;
  name?: string | null;
  notes?: string | null;
}
export interface ListEnvelope {
  list: RemoteList;
  items?: WishItem[] | null;
  ownerToken?: string | null;
}
export interface ItemEnvelope {
  item: WishItem;
  status?: string;
  updated?: boolean;
}
export interface PhotoChoice {
  url: string;
  source?: string | null;
}

async function call<T>(action: string, params: Record<string, unknown> = {}, timeoutSec = 30): Promise<T> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), timeoutSec * 1000);
  let res: Response;
  try {
    res = await fetch(API_URL, {
      method: "POST",
      headers: { "Content-Type": "application/json", apikey: PUBLISHABLE_KEY },
      body: JSON.stringify({ ...params, action }),
      signal: ctrl.signal,
    });
  } catch (e) {
    if ((e as Error)?.name === "AbortError") throw Errors.timeout();
    throw Errors.offline(); // No connection, or the server could not be reached.
  } finally {
    clearTimeout(timer);
  }
  let body: { error?: string; code?: string } | null = null;
  try {
    body = await res.json();
  } catch {
    /* empty */
  }
  if (!res.ok) {
    if (body?.error) throw new APIError(body.code ?? "E_UNKNOWN", body.error);
    throw Errors.unknown();
  }
  return body as unknown as T;
}

const items = (env: ListEnvelope): ListEnvelope => ({ ...env, items: env.items ? env.items.map(normalizeItem) : env.items });
const item = (env: ItemEnvelope): ItemEnvelope => ({ ...env, item: normalizeItem(env.item) });

export const api = {
  /** Reads a product link without saving anything on the server (lists only in this browser). */
  preview: (url: string, shareToFeed: boolean) => call<ItemEnvelope>("preview", { url, shareToFeed }, 40).then(item),
  publish: (name: string, notes: string, list: WishItem[]) =>
    call<ListEnvelope>("publish_list", { name, notes, items: list }, 40).then(items),
  setNotes: (pin: string, ownerToken: string, notes: string) => call<ListEnvelope>("set_list_notes", { pin, ownerToken, notes }),
  open: (pin: string) => call<ListEnvelope>("open_list", { pin }).then(items),
  rename: (pin: string, ownerToken: string, name: string) => call<ListEnvelope>("rename_list", { pin, ownerToken, name }),
  unshare: (pin: string, ownerToken: string) => call<{ ok?: boolean }>("unshare_list", { pin, ownerToken }),
  addItem: (pin: string, url: string, shareToFeed: boolean) => call<ItemEnvelope>("add_item", { pin, url, shareToFeed }, 40).then(item),
  refreshItem: (pin: string, itemId: string, recheckPhoto = false) =>
    call<ItemEnvelope>("refresh_item", recheckPhoto ? { pin, itemId, recheckPhoto } : { pin, itemId }, 40).then(item),
  updateItem: (pin: string, itemId: string, patch: Record<string, unknown>) =>
    call<ItemEnvelope>("update_item", { ...patch, pin, itemId }).then(item),
  deleteItem: (pin: string, itemId: string) => call<{ ok?: boolean }>("delete_item", { pin, itemId }),
  photos: (url: string, title?: string | null) =>
    call<{ photos: PhotoChoice[] }>("photos", title ? { url, title } : { url }, 40),
  latestGifts: () => call<{ enabled: boolean; gifts: Gift[] }>("latest_gifts"),
};

export const Patch = {
  edits: (f: { title?: string | null; brand?: string | null; price?: number | null; note?: string | null }) => ({
    title: f.title ?? null,
    brand: f.brand ?? null,
    price: f.price ?? null,
    note: f.note ?? null,
  }),
  photo: (url: string | null) => ({ imageUrl: url }),
  claim: (claimed: boolean, by: string | null) => ({ claimed, claimedBy: by }),
};
