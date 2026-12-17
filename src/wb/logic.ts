// Port of the iOS app's WishLogic + models (ios/Wishbone/Core). Keep the two in step.

export type ItemStatus = "full" | "partial";

/** A product on a wishlist. Same snake_case shape as the wishbone-api server and the iOS app. */
export interface WishItem {
  id: string;
  url: string;
  affiliate_url?: string | null;
  merchant?: string | null;
  title?: string | null;
  brand?: string | null;
  price?: number | null;
  image_url?: string | null;
  /** The person chose this photo with Change photo, so Refresh keeps it. */
  image_picked?: boolean;
  status: ItemStatus;
  claimed: boolean;
  claimed_by?: string | null;
  note?: string | null;
  created_at: string;
}

/** Present only when sharing is on for a list (or it is someone else's shared list). */
export interface ShareInfo {
  pin: string;
  remoteID: string;
  /** Held only by the browser that shared the list. Needed to rename it or stop sharing. */
  ownerToken?: string | null;
}

export type Occasion = "birthday" | "holidays" | "wedding" | "pets" | "home" | "me" | "general";

export const OCCASION_CHOICES: Occasion[] = ["birthday", "holidays", "wedding", "pets", "home", "me"];

export const OCCASION_LABEL: Record<Occasion, string> = {
  birthday: "Birthday",
  holidays: "Holidays",
  wedding: "Finds",
  pets: "Pets",
  home: "Home",
  me: "Just me",
  general: "Wishlist",
};

export const OCCASION_NAME: Record<Occasion, string> = {
  birthday: "My birthday",
  holidays: "Holiday wishlist",
  wedding: "My finds",
  pets: "Pet wishlist",
  home: "Home wishlist",
  me: "Things I want",
  general: "My wishlist",
};

export function parseOccasion(raw: unknown): Occasion {
  if (raw === "baby") return "pets"; // "baby" was the fourth choice before Pets took its place.
  return (Object.keys(OCCASION_LABEL) as Occasion[]).includes(raw as Occasion) ? (raw as Occasion) : "general";
}

/** A wishlist saved in this browser. */
export interface Wishlist {
  id: string;
  name: string;
  items: WishItem[];
  createdAt: string;
  updatedAt: string;
  share?: ShareInfo | null;
  /** Hide who claimed what (for the person whose wishlist it is). */
  surpriseMode: boolean;
  lastSynced?: string | null;
  occasion: Occasion;
  /** Sizes, colours, anything worth knowing. Shared with friends. */
  notes: string;
}

export const isShared = (l: Wishlist) => !!l.share;
export const isOwner = (s?: ShareInfo | null) => !!s?.ownerToken;
export const isOwnedHere = (l: Wishlist) => !l.share || isOwner(l.share);
/** Claims are visible unless the owner turned on surprise mode. */
export const showsClaims = (l: Wishlist) => !(l.surpriseMode && isOwnedHere(l));

export interface Gift {
  id: string;
  title?: string | null;
  price?: number | null;
  image_url?: string | null;
  merchant?: string | null;
  product_url: string;
  affiliate_url?: string | null;
}

export type SortOrder = "priceHighToLow" | "priceLowToHigh" | "newest";
export const SORT_ORDERS: SortOrder[] = ["priceHighToLow", "priceLowToHigh", "newest"];
export const SORT_LABEL: Record<SortOrder, string> = {
  priceHighToLow: "Price: High to Low",
  priceLowToHigh: "Price: Low to High",
  newest: "Newest First",
};
export const SORT_CHIP: Record<SortOrder, string> = {
  priceHighToLow: "Priciest",
  priceLowToHigh: "Cheapest",
  newest: "Newest",
};

export const PIN_LENGTH = 6;

export function uuid(): string {
  if (typeof crypto !== "undefined" && "randomUUID" in crypto) return crypto.randomUUID().toUpperCase();
  return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx"
    .replace(/[xy]/g, (c) => {
      const r = (Math.random() * 16) | 0;
      return (c === "x" ? r : (r & 0x3) | 0x8).toString(16);
    })
    .toUpperCase();
}

function parseURL(s: string): URL | null {
  try {
    return new URL(s);
  } catch {
    return null;
  }
}

/** Server items can arrive with prices as strings and missing fields. */
// eslint-disable-next-line @typescript-eslint/no-explicit-any -- server and storage rows are loosely typed
export function normalizeItem(raw: any): WishItem {
  const price = raw?.price == null || raw.price === "" ? null : Number(raw.price);
  return {
    id: raw?.id ? String(raw.id) : uuid(),
    url: String(raw?.url ?? ""),
    affiliate_url: raw?.affiliate_url ?? null,
    merchant: raw?.merchant ?? null,
    title: raw?.title ?? null,
    brand: raw?.brand ?? null,
    price: price != null && Number.isFinite(price) ? price : null,
    image_url: raw?.image_url ?? null,
    image_picked: !!raw?.image_picked,
    status: raw?.status === "partial" ? "partial" : "full",
    claimed: !!raw?.claimed,
    claimed_by: raw?.claimed_by ?? null,
    note: raw?.note ?? null,
    created_at: raw?.created_at ?? new Date().toISOString(),
  };
}

export const WishLogic = {
  /** Finds the first web link in pasted text, or treats a bare domain as a link. */
  extractURL(text: string): string | null {
    return WishLogic.extractURLs(text)[0] ?? null;
  },

  /** Every distinct web link in pasted text, in order. */
  extractURLs(text: string): string[] {
    const cleaned = text.replace(/[\u201C\u201D\u2018\u2019<>]/g, " ").trim();
    if (!cleaned) return [];
    const found: string[] = [];
    const keys = new Set<string>();
    const keep = (s: string) => {
      const key = WishLogic.linkKey(s);
      if (!keys.has(key)) {
        keys.add(key);
        found.push(s);
      }
    };

    for (const m of cleaned.matchAll(/https?:\/\/[^\s"'<>]+/gi)) {
      let candidate = m[0];
      while (candidate && ".,;:!?)]}".includes(candidate[candidate.length - 1])) candidate = candidate.slice(0, -1);
      const url = parseURL(candidate);
      if (!url || !url.hostname.includes(".")) continue;
      keep(WishLogic.upgradeToHTTPS(url.href));
    }

    for (const line of cleaned.split(/\r?\n/)) {
      const t = line.trim();
      if (!t || t.toLowerCase().startsWith("http") || t.includes(" ") || t.includes("@") || t.includes(":") || !t.includes(".")) continue;
      const url = parseURL("https://" + t);
      if (!url || !url.hostname.includes(".")) continue;
      const tld = url.hostname.split(".").pop() ?? "";
      if (tld.length < 2 || !/^[a-z]+$/i.test(tld)) continue;
      keep(url.href);
    }
    return found;
  },

  /** ".../wool-blend-relaxed-fit-coat-p08281615.html" → "Wool blend relaxed fit coat". */
  titleFromURL(urlString: string): string | null {
    const url = parseURL(urlString);
    if (!url) return null;
    const segments = url.pathname.split("/").filter(Boolean);
    if (!segments.length) return null;
    let best = segments[0];
    for (const s of segments) if (WishLogic.wordiness(s) > WishLogic.wordiness(best)) best = s;
    if (WishLogic.wordiness(best) < 2) return null;
    let decoded = best;
    try {
      decoded = decodeURIComponent(best);
    } catch {
      /* keep as is */
    }
    decoded = decoded.replace(/\.(html?|php|aspx?)$/, "");
    const words = decoded.split(/[-_+ ]/).filter((w) => {
      if (!w) return false;
      const digits = (w.match(/\d/g) ?? []).length;
      return !(digits >= 4 && digits * 2 >= w.length);
    });
    if (words.length < 2) return null;
    const sentence = words.join(" ").toLowerCase();
    return sentence.charAt(0).toUpperCase() + sentence.slice(1);
  },

  wordiness(segment: string): number {
    return segment
      .split(/[-_+ ]/)
      .filter((w) => w.length >= 3 && /[a-z]/i.test(w) && (w.match(/\d/g) ?? []).length * 2 < w.length).length;
  },

  /** Compares links loosely so the same product isn't added twice. */
  linkKey(urlString: string): string {
    const url = parseURL(urlString);
    if (!url || !url.hostname) return urlString.toLowerCase();
    const host = url.hostname.toLowerCase().replace(/^(www|m|mobile)\./, "");
    const path = url.pathname;
    if (host.includes("amazon.")) {
      const m = path.match(/\/(dp|gp\/product|gp\/aw\/d)\/([A-Za-z0-9]{10})/);
      if (m) return `amazon/${m[2].toUpperCase()}`;
    }
    const tracking = ["utm_", "fbclid", "gclid", "ref", "tag", "psc", "th", "mc_", "igshid", "srsltid"];
    const query = [...url.searchParams.entries()]
      .filter(([k]) => !tracking.some((t) => k.toLowerCase().startsWith(t)))
      .map(([k, v]) => `${k}=${v}`)
      .sort()
      .join("&");
    const trimmed = path.replace(/\/+$/, "");
    return host + trimmed.toLowerCase() + (query ? "?" + query : "");
  },

  upgradeToHTTPS(s: string): string {
    return s.toLowerCase().startsWith("http://") ? "https://" + s.slice(7) : s;
  },

  /** "from eBay" → "Ebay", "NIKE" → "Nike". */
  cleanBrand(raw?: string | null): string | null {
    let s = raw?.trim();
    if (!s) return null;
    s = s.replace(/^from\s+/i, "");
    const out = s
      .split(" ")
      .filter(Boolean)
      .map((w) => w.charAt(0).toUpperCase() + w.slice(1).toLowerCase())
      .join(" ");
    return out || null;
  },

  /** Store name from a link: "https://m.ebay.com/itm/1" → "Ebay". */
  merchant(urlString: string): string | null {
    const host = parseURL(urlString)?.hostname.toLowerCase();
    if (!host) return null;
    const first = host.replace(/^(www|m|mobile|shop)\./, "").split(".")[0];
    return first ? first.charAt(0).toUpperCase() + first.slice(1) : null;
  },

  formatPrice(value?: number | null): string | null {
    if (value == null || !(value > 0)) return null;
    return currency.format(value);
  },

  formatTotal(value: number): string {
    return currency.format(value || 0);
  },

  /** "$845", "$2k", "$12k", "$1.2M". */
  formatShortTotal(value: number): string {
    const v = Math.max(0, value);
    if (v < 999.5) return `$${Math.round(v)}`;
    if (v < 999_500) return `$${Math.round(v / 1000)}k`;
    const millions = Math.round(v / 100_000) / 10;
    return `$${millions === Math.round(millions) ? String(millions) : millions.toFixed(1)}M`;
  },

  /** "$1,299.99" → 1299.99. Empty means no price. */
  parsePrice(text: string): number | null {
    const v = parseFloat(text.replace(/[^0-9.]/g, ""));
    if (!Number.isFinite(v) || v <= 0) return null;
    return Math.round(v * 100) / 100;
  },

  totals(items: WishItem[]) {
    const total = items.reduce((s, i) => s + (i.price ?? 0), 0);
    const remaining = items.filter((i) => !i.claimed).reduce((s, i) => s + (i.price ?? 0), 0);
    return { total, remaining, claimedCount: items.filter((i) => i.claimed).length };
  },

  sorted(items: WishItem[], order: SortOrder): WishItem[] {
    const t = (i: WishItem) => new Date(i.created_at).getTime() || 0;
    const copy = [...items];
    switch (order) {
      case "newest":
        return copy.sort((a, b) => t(b) - t(a));
      case "priceHighToLow":
        return copy.sort((a, b) => {
          const pa = a.price ?? 0,
            pb = b.price ?? 0;
          return pa === pb ? t(b) - t(a) : pb - pa;
        });
      case "priceLowToHigh":
        return copy.sort((a, b) => {
          const pa = a.price ?? Number.MAX_VALUE,
            pb = b.price ?? Number.MAX_VALUE;
          return pa === pb ? t(b) - t(a) : pa - pb;
        });
    }
  },

  isValidPin(s: string): boolean {
    return new RegExp(`^\\d{${PIN_LENGTH}}$`).test(s);
  },

  /** The web link for a shared list. Opens in any browser; the PIN works in the iPhone app too. */
  shareURL(pin: string): string {
    const origin = typeof window !== "undefined" ? window.location.origin : "https://wishbone-share-list.lovable.app";
    return `${origin}/list/${pin}`;
  },

  shareMessage(listName: string, pin: string): string {
    return `🎁 Here's my wishlist "${listName}" on Wishbone.\nOpen it here: ${WishLogic.shareURL(pin)}\nOr in the Wishbone app, go to Friends → Open a friend's list and enter PIN ${pin}.`;
  },

  /** A Google Shopping thumbnail: what the server's fallback used to save, sometimes from another seller. */
  isShoppingThumb(url?: string | null): boolean {
    const host = url ? parseURL(url)?.hostname : null;
    return !!host && host.startsWith("encrypted-tbn") && host.endsWith(".gstatic.com") && url!.includes("/shopping");
  },

  host(urlString: string): string {
    return (parseURL(urlString)?.hostname ?? urlString).replace(/^(www|m)\./, "");
  },
};

const currency = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD" });

export function displayBrand(item: WishItem): string {
  return WishLogic.cleanBrand(item.brand) ?? WishLogic.cleanBrand(item.merchant) ?? WishLogic.merchant(item.url) ?? "Unknown";
}

export function displayTitle(item: WishItem): string {
  const t = item.title?.trim();
  const host = parseURL(item.url)?.hostname.toLowerCase().replace("www.", "");
  if (t && t.toLowerCase() !== host) return t;
  return WishLogic.titleFromURL(item.url) ?? parseURL(item.url)?.hostname.replace("www.", "") ?? "Untitled product";
}

/** Affiliate link when there is one (Amazon), else the product link. */
export function openURL(item: { affiliate_url?: string | null; url: string }): string | null {
  const u = item.affiliate_url || item.url;
  const p = parseURL(u);
  return p && (p.protocol === "http:" || p.protocol === "https:") ? p.href : null;
}

export function listSummary(list: Wishlist): string {
  const count = list.items.length;
  if (!count) return "No gifts yet";
  return `${count === 1 ? "1 gift" : `${count} gifts`} · ${WishLogic.formatTotal(WishLogic.totals(list.items).total)}`;
}

// MARK: Batch import

export type ImportState = { kind: "waiting" } | { kind: "adding" } | { kind: "added" } | { kind: "linkOnly" } | { kind: "failed"; message: string };

export interface ImportRow {
  url: string;
  selected: boolean;
  duplicate: boolean;
  state: ImportState;
}

export const BatchImport = {
  rows(text: string, existing: WishItem[]): ImportRow[] {
    const keys = new Set(existing.map((i) => WishLogic.linkKey(i.url)));
    return WishLogic.extractURLs(text).map((url) => {
      const dup = keys.has(WishLogic.linkKey(url));
      return { url, selected: !dup, duplicate: dup, state: { kind: "waiting" } };
    });
  },

  detail(url: string): string {
    const u = parseURL(url);
    if (!u) return url;
    const skip = ["dp", "p", "products", "product", "item", "ip", "listing", "gp", "a", "-"];
    const parts = u.pathname.split("/").filter((p) => p && !skip.includes(p.toLowerCase()));
    let best = parts[0] ?? "";
    for (const p of parts) if (WishLogic.wordiness(p) > WishLogic.wordiness(best)) best = p;
    let readable = best;
    try {
      readable = decodeURIComponent(best);
    } catch {
      /* keep */
    }
    readable = readable.replace(/\.(html?|php|aspx?)$/, "").replace(/[-_+]/g, " ").trim();
    return readable || u.pathname;
  },

  summary(rows: ImportRow[]) {
    const s = { added: 0, linkOnly: 0, failed: 0, pending: 0 };
    for (const r of rows) {
      if (!r.selected) continue;
      if (r.state.kind === "added") s.added++;
      else if (r.state.kind === "linkOnly") s.linkOnly++;
      else if (r.state.kind === "failed") s.failed++;
      else s.pending++;
    }
    return { ...s, total: s.added + s.linkOnly + s.failed + s.pending, finished: s.added + s.linkOnly + s.failed };
  },
};
