// wishbone-api: the single server endpoint for the Wishbone iOS app.
// All wb_* tables are service-role only; the app never talks to the database directly.
// Optional secret: SERPAPI_API_KEY (or SERPAPI_KEY), used when a store blocks direct reads.
import { createClient } from "npm:@supabase/supabase-js@2.75.1";
import {
  ApiError, affiliate, decode, fetchHtml, isShoppingThumb, merchantFrom, pageImages, pickShoppingResult, rankPhotos, slugQuery, normalizeUrl,
  parseHtml, type Product, shopify, toPrice,
} from "./parse.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
};
const VERSION = "1.4.0";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

function serpKey(): string | undefined {
  return Deno.env.get("SERPAPI_API_KEY") ?? Deno.env.get("SERPAPI_KEY") ?? undefined;
}

async function serpGet(params: Record<string, string>, key: string): Promise<any> {
  const s = new URL("https://serpapi.com/search.json");
  for (const [k, v] of Object.entries(params)) s.searchParams.set(k, v);
  s.searchParams.set("api_key", key);
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), 8000);
  try {
    const r = await fetch(s, { signal: ctrl.signal });
    if (!r.ok) {
      console.log(JSON.stringify({ serpapi: params.engine, status: r.status }));
      return undefined;
    }
    return await r.json();
  } catch {
    return undefined;
  } finally {
    clearTimeout(t);
  }
}

// The product name to search for: from the link, or (for links like /dp/ASIN) what Google calls the page.
async function searchName(url: string, key: string): Promise<string> {
  const query = slugQuery(url);
  if (query) return query;
  const g = await serpGet({ engine: "google", q: url, num: "3", gl: "us", hl: "en" }, key);
  const hit = g?.organic_results?.find((o: any) => typeof o?.link === "string" && o.link.includes(new URL(url).hostname.replace(/^www\./, "")))
    ?? g?.organic_results?.[0];
  return hit?.title ? decode(String(hit.title)).replace(/\s*[|:–-]\s*[^|:–-]{2,40}$/, "") : "";
}

// For stores that block direct reads (Zara, Target, Etsy, Walmart…): find the product on Google Shopping by the
// name in its link. Only a result sold by the same store is trusted: another seller's photo is often a different
// colour or a used item. With no such result the gift keeps just its name, and the app shows a placeholder.
async function serpApi(url: string, key: string): Promise<Product> {
  const merchant = merchantFrom(url).toLowerCase();
  const query = await searchName(url, key);
  if (!query) return {};
  const d = await serpGet({ engine: "google_shopping", q: `${query} ${merchant}`.trim(), gl: "us", hl: "en", num: "10" }, key);
  const results: any[] = d?.shopping_results ?? [];
  const p = pickShoppingResult(results, url);
  if (!p) return { title: titleCase(query) };
  return {
    title: decode(String(p.title ?? "")).trim() || titleCase(query),
    brand: undefined,
    price: typeof p.extracted_price === "number" ? p.extracted_price : toPrice(p.price),
    imageUrl: p.thumbnail ?? p.serpapi_thumbnail,
  };
}

function titleCase(s: string): string {
  return s.replace(/\b\w/g, (c) => c.toUpperCase());
}

async function lookup(url: string): Promise<{ product: Product; adapter: string }> {
  if (/\/products\//.test(new URL(url).pathname)) {
    const s = await shopify(url);
    if (s.title && s.imageUrl) return { product: s, adapter: "shopify" };
  }
  let html = await fetchHtml(url, 7000);
  if (!html || html.length < 10_000) {
    await new Promise((r) => setTimeout(r, 700));
    html = (await fetchHtml(url, 5000)) ?? html;
  }
  const parsed = html ? parseHtml(html, url) : {};
  if (parsed.title && parsed.imageUrl) return { product: parsed, adapter: "html" };
  // The store blocked us or gave too little: fill the gaps from SerpAPI.
  const key = serpKey();
  if (key) {
    const s = (await cached(`serp:${url}`, 72, async () => {
      const p = await serpApi(url, key);
      return p.title || p.imageUrl ? p : undefined;
    })) ?? {};
    if (s.title || s.imageUrl) {
      return {
        product: {
          title: parsed.title?.trim() || s.title?.trim() || undefined,
          brand: parsed.brand || s.brand,
          price: parsed.price ?? s.price,
          imageUrl: parsed.imageUrl || s.imageUrl,
        },
        adapter: parsed.title || parsed.imageUrl ? "html+serpapi" : "serpapi",
      };
    }
  }
  return { product: parsed, adapter: html ? "html" : "none" };
}

// Photo choices for one product: the store page's own photos, then Google Images from the same store,
// then Google Shopping and wider image results. Resale sites are left out.
// SerpAPI answers are cached so the same product never costs twice in a row.
async function cached<T>(key: string, maxAgeHours: number, make: () => Promise<T | undefined>): Promise<T | undefined> {
  const since = new Date(Date.now() - maxAgeHours * 3600_000).toISOString();
  const { data } = await db.from("wb_serp_cache").select("value").eq("key", key).gte("created_at", since).maybeSingle();
  if (data) return data.value as T;
  const value = await make();
  if (value !== undefined) {
    await db.from("wb_serp_cache").upsert({ key, value, created_at: new Date().toISOString() }).then(() => {}, () => {});
  }
  return value;
}

type Candidate = { url?: unknown; source?: unknown; link?: unknown; product_link?: unknown; from: string };

// Enough of the store's own photos to choose from; wider searches only run when there are fewer.
const ENOUGH_OWN = 9;

// Photo choices for one product: the store page's own photos and same-site Google Images first. Google Shopping
// and wider image results are searched only when those give too few. Resale sites are left out.
async function photos(url: string, title: string | undefined): Promise<{ url: string; source: string }[]> {
  const key = serpKey();
  const host = new URL(url).hostname.replace(/^www\./, "");
  const merchant = merchantFrom(url);
  const page = fetchHtml(url, 6000).then((html) => {
    if (!html) return [] as string[];
    const main = parseHtml(html, url).imageUrl;
    return [...(main ? [main] : []), ...pageImages(html, url)];
  });
  const name = title?.trim() || (key ? await searchName(url, key) : slugQuery(url));
  const candidates: Candidate[] = [];
  const add = (list: Candidate[]) => candidates.push(...list);
  const ownCount = () => rankPhotos(candidates, url).filter((p) => p.source === merchant).length;

  const sameSite = key && name
    ? serpGet({ engine: "google_images", q: `${name} site:${host}`, gl: "us", hl: "en" }, key)
    : Promise.resolve(undefined);
  const [own, site] = await Promise.all([page, sameSite]);
  add(own.map((u) => ({ url: u, from: "page" })));
  add((site?.images_results ?? []).map((r: any) => ({ url: r.original, source: r.source ?? merchant, link: r.link, from: "images" })));

  if (key && name && ownCount() < ENOUGH_OWN) {
    const shopping = await serpGet({ engine: "google_shopping", q: `${name} ${merchant}`, gl: "us", hl: "en", num: "20" }, key);
    add((shopping?.shopping_results ?? []).map((r: any) => ({
      url: r.thumbnail ?? r.serpapi_thumbnail, source: r.source, link: r.link, product_link: r.product_link, from: "shopping",
    })));
  }
  if (key && name && ownCount() < ENOUGH_OWN) {
    const wide = await serpGet({ engine: "google_images", q: `${name} ${merchant}`, gl: "us", hl: "en" }, key);
    add((wide?.images_results ?? []).map((r: any) => ({ url: r.original, source: r.source, link: r.link, from: "images" })));
  }
  return rankPhotos(candidates, url);
}

// ───────────────────────── Data helpers ─────────────────────────
const ITEM_COLS = "id,list_id,url,affiliate_url,merchant,title,brand,price,image_url,image_picked,status,claimed,claimed_by,note,created_at,updated_at";
const LIST_COLS = "id,pin,name,notes,created_at,updated_at";

function cleanPin(pin: unknown): string {
  const s = String(pin ?? "").replace(/\D/g, "");
  if (s.length !== 6) throw new ApiError(400, "E_PIN_INVALID", "A PIN has 6 digits.");
  return s;
}

async function callerKey(req: Request): Promise<string> {
  const ip = req.headers.get("x-forwarded-for")?.split(",")[0].trim() ?? "unknown";
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`wb:${ip}`));
  return [...new Uint8Array(buf)].slice(0, 12).map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function listByPin(pin: string, req?: Request) {
  if (req) {
    const caller = await callerKey(req);
    const since = new Date(Date.now() - 10 * 60_000).toISOString();
    const { count } = await db.from("wb_pin_attempts").select("id", { count: "exact", head: true }).eq("caller", caller).gte("at", since);
    if ((count ?? 0) >= 25) throw new ApiError(429, "E_RATE_LIMIT", "Too many wrong PINs. Try again in a few minutes.");
    const { data } = await db.from("wb_lists").select(LIST_COLS).eq("pin", pin).maybeSingle();
    if (!data) {
      await db.from("wb_pin_attempts").insert({ caller });
      throw new ApiError(404, "E_NOT_FOUND", "No wishlist has that PIN.");
    }
    return data;
  }
  const { data } = await db.from("wb_lists").select(LIST_COLS).eq("pin", pin).maybeSingle();
  if (!data) throw new ApiError(404, "E_NOT_FOUND", "No wishlist has that PIN.");
  return data;
}

async function itemsFor(listId: string) {
  const { data, error } = await db.from("wb_items").select(ITEM_COLS).eq("list_id", listId).order("created_at", { ascending: false });
  if (error) throw error;
  return data ?? [];
}

async function setting(key: string): Promise<string | undefined> {
  const { data } = await db.from("wb_settings").select("value").eq("key", key).maybeSingle();
  return data?.value;
}

function trimText(v: unknown, max: number): string | null {
  if (v == null) return null;
  const s = String(v).trim();
  return s ? s.slice(0, max) : null;
}


async function sha256(s: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function randomToken(): string {
  return [...crypto.getRandomValues(new Uint8Array(24))].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function ownedList(b: any) {
  const pin = cleanPin(b.pin);
  const { data } = await db.from("wb_lists").select(`${LIST_COLS},owner_hash`).eq("pin", pin).maybeSingle();
  if (!data) throw new ApiError(404, "E_NOT_FOUND", "No wishlist has that PIN.");
  if (!data.owner_hash || typeof b.ownerToken !== "string" || (await sha256(b.ownerToken)) !== data.owner_hash) {
    throw new ApiError(403, "E_NOT_OWNER", "Only the phone that shared this list can do that.");
  }
  return data;
}

// Normalizes a pasted link and reads the product. Never fails for a valid URL: partial items keep the link.
async function enrich(raw: unknown) {
  if (!raw || typeof raw !== "string") throw new ApiError(400, "E_URL_INVALID", "That doesn't look like a product link.");
  let url: string;
  try { url = normalizeUrl(raw); } catch (e) {
    if (e instanceof ApiError) throw e;
    throw new ApiError(400, "E_URL_INVALID", "That doesn't look like a product link.");
  }
  const tag = (await setting("amazon_associate_tag")) ?? "wishbone05-20";
  const started = Date.now();
  const { product, adapter } = await lookup(url);
  const status = product.title || product.imageUrl ? "full" : "partial";
  console.log(JSON.stringify({ host: new URL(url).hostname, adapter, status, ms: Date.now() - started }));
  return {
    status, adapter,
    item: {
      url, original_url: raw.slice(0, 2000), canonical_url: url, affiliate_url: affiliate(url, tag), merchant: merchantFrom(url),
      title: product.title ?? null, brand: product.brand ?? null, price: product.price ?? null,
      image_url: product.imageUrl ?? null, status,
    },
  };
}

async function addToFeed(itemId: string | null, it: any) {
  if (!it.image_url) return;
  await db.from("wb_latest_gifts").insert({
    item_id: itemId, title: it.title, price: it.price, image_url: it.image_url,
    merchant: it.merchant, product_url: it.url, affiliate_url: it.affiliate_url,
  });
}

// ───────────────────────── Actions ─────────────────────────
async function handle(action: string, b: any, req: Request): Promise<unknown> {
  switch (action) {
    case "health":
      return { ok: true, version: VERSION, time: new Date().toISOString() };

    case "preview": {
      // Local (unshared) lists live only on the device: this reads a product link and stores nothing,
      // except an anonymous card in the "Latest gift ideas" feed when the person opted in.
      const p = await enrich(b.url);
      if (b.shareToFeed === true && p.status === "full") await addToFeed(null, p.item);
      return { status: p.status, adapterUsed: p.adapter, item: p.item };
    }

    case "photos": {
      // Photo choices for "Change photo". Reads only; nothing is stored.
      let url: string;
      try { url = normalizeUrl(String(b.url ?? "")); } catch {
        throw new ApiError(400, "E_URL_INVALID", "That doesn't look like a product link.");
      }
      const title = trimText(b.title, 200) ?? undefined;
      const found = await cached(`photos:${url}|${title ?? ""}`, 24 * 7, async () => {
        const list = await photos(url, title);
        return list.length ? list : undefined; // an empty answer is tried again next time
      });
      return { photos: found ?? [] };
    }

    case "publish_list": {
      // Turns on sharing for a device list: copies it to the server and returns its PIN + an owner token.
      const name = trimText(b.name, 60);
      const items = Array.isArray(b.items) ? b.items.slice(0, 500) : [];
      const ownerToken = randomToken();
      const ownerHash = await sha256(ownerToken);
      let list: any;
      for (let i = 0; i < 8 && !list; i++) {
        const pin = String(100000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 900000));
        const { data, error } = await db.from("wb_lists").insert({ pin, name, notes: trimText(b.notes, 1000), owner_hash: ownerHash }).select(LIST_COLS).single();
        if (!error) list = data;
        else if (error.code !== "23505") throw error;
      }
      if (!list) throw new ApiError(500, "E_UNKNOWN", "Couldn't share right now. Try again.");
      if (items.length) {
        const rows = items.filter((it: any) => typeof it?.url === "string").map((it: any) => ({
          list_id: list.id, url: String(it.url).slice(0, 2000), affiliate_url: trimText(it.affiliate_url, 2000),
          merchant: trimText(it.merchant, 80), title: trimText(it.title, 200), brand: trimText(it.brand, 80),
          price: toPrice(it.price) ?? null, image_url: trimText(it.image_url, 2000), image_picked: it.image_picked === true,
          status: it.status === "partial" ? "partial" : "full", claimed: !!it.claimed,
          claimed_by: it.claimed ? trimText(it.claimed_by, 40) : null, note: trimText(it.note, 500),
          created_at: typeof it.created_at === "string" ? it.created_at : new Date().toISOString(),
        }));
        const { error } = await db.from("wb_items").insert(rows);
        if (error) {
          await db.from("wb_lists").delete().eq("id", list.id);
          throw error;
        }
      }
      return { list, items: await itemsFor(list.id), ownerToken };
    }

    case "open_list": {
      const list = await listByPin(cleanPin(b.pin), req);
      return { list, items: await itemsFor(list.id) };
    }

    case "rename_list": {
      const list = await ownedList(b);
      const { data, error } = await db.from("wb_lists").update({ name: trimText(b.name, 60), updated_at: new Date().toISOString() })
        .eq("id", list.id).select(LIST_COLS).single();
      if (error) throw error;
      return { list: data };
    }

    case "set_list_notes": {
      const list = await ownedList(b);
      const { data, error } = await db.from("wb_lists").update({ notes: trimText(b.notes, 1000), updated_at: new Date().toISOString() })
        .eq("id", list.id).select(LIST_COLS).single();
      if (error) throw error;
      return { list: data };
    }

    case "unshare_list": {
      const list = await ownedList(b);
      const { error } = await db.from("wb_lists").delete().eq("id", list.id);
      if (error) throw error;
      return { ok: true };
    }

    case "add_item": {
      const list = await listByPin(cleanPin(b.pin));
      const p = await enrich(b.url);
      const { data: item, error } = await db.from("wb_items").insert({ list_id: list.id, ...p.item }).select(ITEM_COLS).single();
      if (error) throw error;
      if (b.shareToFeed === true && p.status === "full") await addToFeed(item.id, item);
      return { status: p.status, adapterUsed: p.adapter, item };
    }

    case "refresh_item": {
      const list = await listByPin(cleanPin(b.pin));
      const { data: cur } = await db.from("wb_items").select(ITEM_COLS).eq("id", b.itemId).eq("list_id", list.id).maybeSingle();
      if (!cur) throw new ApiError(404, "E_NOT_FOUND", "That item is gone.");
      const { product } = await lookup(cur.url);
      const patch: Record<string, unknown> = { updated_at: new Date().toISOString() };
      if (product.title) patch.title = product.title;
      if (product.brand) patch.brand = product.brand;
      if (product.price) patch.price = product.price;
      // A photo the person picked themselves is kept.
      if (product.imageUrl && !cur.image_picked) patch.image_url = product.imageUrl;
      // Rechecking a photo from the old Shopping fallback: with no same-store photo now, show none rather than
      // another seller's.
      if (b.recheckPhoto === true && !cur.image_picked && isShoppingThumb(cur.image_url)) patch.image_url = product.imageUrl ?? null;
      if (product.title || product.imageUrl || cur.title || cur.image_url) patch.status = "full";
      const { data, error } = await db.from("wb_items").update(patch).eq("id", cur.id).select(ITEM_COLS).single();
      if (error) throw error;
      return { item: data, updated: !!(product.title || product.imageUrl || product.price) };
    }

    case "update_item": {
      const list = await listByPin(cleanPin(b.pin));
      const patch: Record<string, unknown> = { updated_at: new Date().toISOString() };
      if ("title" in b) patch.title = trimText(b.title, 200);
      if ("brand" in b) patch.brand = trimText(b.brand, 80);
      if ("note" in b) patch.note = trimText(b.note, 500);
      if ("price" in b) patch.price = b.price == null || b.price === "" ? null : toPrice(b.price) ?? null;
      if ("claimed" in b) {
        patch.claimed = !!b.claimed;
        patch.claimed_by = b.claimed ? trimText(b.claimedBy, 40) : null;
      }
      if ("imageUrl" in b) {
        const img = b.imageUrl == null || b.imageUrl === "" ? null : trimText(b.imageUrl, 2000);
        if (img && !/^https:\/\/[^\s]+$/.test(img)) throw new ApiError(400, "E_BAD_IMAGE", "That photo link doesn't work.");
        patch.image_url = img;
        patch.image_picked = true;
      }
      if (patch.title) patch.status = "full";
      const { data, error } = await db.from("wb_items").update(patch).eq("id", b.itemId).eq("list_id", list.id).select(ITEM_COLS).maybeSingle();
      if (error) throw error;
      if (!data) throw new ApiError(404, "E_NOT_FOUND", "That item is gone.");
      return { item: data };
    }

    case "delete_item": {
      const list = await listByPin(cleanPin(b.pin));
      const { error } = await db.from("wb_items").delete().eq("id", b.itemId).eq("list_id", list.id);
      if (error) throw error;
      return { ok: true };
    }

    case "latest_gifts": {
      if ((await setting("show_latest_gifts_feed")) === "false") return { enabled: false, gifts: [] };
      const { data, error } = await db.from("wb_latest_gifts")
        .select("id,title,price,image_url,merchant,product_url,affiliate_url,added_at")
        .not("image_url", "is", null).order("added_at", { ascending: false }).limit(20);
      if (error) throw error;
      return { enabled: true, gifts: data ?? [] };
    }

    default:
      throw new ApiError(400, "E_BAD_ACTION", "Unknown action.");
  }
}

if (import.meta.main) {
  Deno.serve(async (req) => {
    if (req.method === "OPTIONS") return new Response(null, { headers: cors });
    try {
      if (req.method === "GET") return json(await handle("health", {}, req));
      const body = await req.json().catch(() => ({}));
      return json(await handle(String(body.action ?? ""), body, req));
    } catch (e) {
      if (e instanceof ApiError) return json({ error: e.message, code: e.code }, e.status);
      console.error(e);
      return json({ error: "Couldn't do that right now. Try again.", code: "E_UNKNOWN" }, 500);
    }
  });
}
