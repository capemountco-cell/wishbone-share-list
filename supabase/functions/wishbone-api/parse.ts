// Pure URL + product-page parsing for wishbone-api (no I/O except shopify()/fetchHtml()). Unit-tested in parse_test.ts.

export class ApiError extends Error {
  constructor(public status: number, public code: string, message: string) {
    super(message);
  }
}

// ───────────────────────── URL helpers ─────────────────────────
const TRACKING = [/^utm_/i, /^fbclid$/i, /^gclid$/i, /^ref_?$/i, /^ref_/i, /^tag$/i, /^psc$/i, /^th$/i, /^mc_/i, /^igshid$/i];

export function normalizeUrl(raw: string): string {
  let s = raw.trim().replace(/[“”‘’"'<>]/g, "").replace(/\s+/g, "");
  if (!/^https?:\/\//i.test(s)) s = `https://${s}`;
  const u = new URL(s);
  if (!u.hostname.includes(".")) throw new ApiError(400, "E_URL_INVALID", "That doesn't look like a product link.");
  for (const k of [...u.searchParams.keys()]) if (TRACKING.some((r) => r.test(k))) u.searchParams.delete(k);
  u.hash = "";
  if (u.hostname.includes("amazon.")) {
    const m = u.pathname.match(/\/(?:dp|gp\/product|gp\/aw\/d)\/([A-Z0-9]{10})/i);
    if (m) {
      u.pathname = `/dp/${m[1].toUpperCase()}`;
      u.search = "";
    }
  }
  return u.toString();
}

export function merchantFrom(url: string): string {
  const host = new URL(url).hostname.replace(/^(www|m|mobile|shop)\./, "");
  const base = host.split(".")[0];
  return base.charAt(0).toUpperCase() + base.slice(1);
}

export function affiliate(url: string, tag: string): string {
  const u = new URL(url);
  if (!u.hostname.includes("amazon.")) return url;
  u.searchParams.set("tag", tag);
  return u.toString();
}

// ───────────────────────── Parsing ─────────────────────────
export type Product = { title?: string; brand?: string; price?: number; imageUrl?: string };

export function decode(s: string): string {
  return s
    .replace(/&quot;/g, '"').replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
    .replace(/&#39;|&#x27;|&apos;/g, "'").replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)))
    .replace(/&[a-z]+;/gi, " ").replace(/\s+/g, " ").trim();
}

export function toPrice(v: unknown): number | undefined {
  if (v == null) return;
  const n = parseFloat(String(v).replace(/[^0-9.]/g, ""));
  return n > 0 && n < 1_000_000 ? Math.round(n * 100) / 100 : undefined;
}

function findProductLd(node: any): any {
  if (!node || typeof node !== "object") return;
  if (Array.isArray(node)) {
    for (const n of node) { const r = findProductLd(n); if (r) return r; }
    return;
  }
  const t = node["@type"];
  if (t === "Product" || (Array.isArray(t) && t.includes("Product")) || t === "ProductGroup") return node;
  if (node["@graph"]) return findProductLd(node["@graph"]);
}

function fromJsonLd(html: string): Product {
  const out: Product = {};
  const re = /<script[^>]+type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi;
  let m;
  while ((m = re.exec(html))) {
    try {
      const p = findProductLd(JSON.parse(m[1].trim()));
      if (!p) continue;
      out.title ??= p.name ? decode(String(p.name)) : undefined;
      const b = p.brand;
      out.brand ??= typeof b === "string" ? b : b?.name;
      const img = Array.isArray(p.image) ? p.image[0] : p.image;
      out.imageUrl ??= typeof img === "string" ? img : img?.url;
      let offers = p.offers ?? p.hasVariant?.[0]?.offers;
      if (Array.isArray(offers)) offers = offers[0];
      out.price ??= toPrice(offers?.price ?? offers?.lowPrice ?? offers?.priceSpecification?.price);
      if (out.title) break;
    } catch { /* ignore bad JSON-LD */ }
  }
  return out;
}

function meta(html: string, prop: string): string | undefined {
  const a = new RegExp(`<meta[^>]+(?:property|name|itemprop)=["']${prop}["'][^>]*content=["']([^"']+)["']`, "i");
  const b = new RegExp(`<meta[^>]+content=["']([^"']+)["'][^>]*(?:property|name|itemprop)=["']${prop}["']`, "i");
  return (html.match(a) ?? html.match(b))?.[1];
}

export function parseHtml(html: string, url: string): Product {
  const host = new URL(url).hostname;
  const p = fromJsonLd(html);
  if (host.includes("amazon.")) {
    p.title ??= html.match(/id="productTitle"[^>]*>([\s\S]*?)<\/span>/i)?.[1];
    p.price ??= toPrice(html.match(/class="a-offscreen">\s*\$?([0-9.,]+)/i)?.[1]);
    p.imageUrl ??= html.match(/data-old-hires="(https?:[^"]+)"/i)?.[1];
    if (!p.imageUrl) {
      const dyn = html.match(/data-a-dynamic-image="([^"]+)"/i)?.[1];
      if (dyn) try { p.imageUrl = Object.keys(JSON.parse(decode(dyn)))[0]; } catch { /* ignore */ }
    }
    p.brand ??= html.match(/id="bylineInfo"[^>]*>(?:Visit the |Brand: )?([^<]+?)(?: Store)?<\/a>/i)?.[1];
  }
  p.title ??= meta(html, "og:title") ?? meta(html, "twitter:title") ?? html.match(/<title[^>]*>([^<]+)<\/title>/i)?.[1];
  if (host.includes("amazon.") && p.title) {
    p.title = decode(p.title).replace(/^Amazon\.[a-z.]+\s*:\s*/i, "").replace(/\s*:\s*[A-Z][\w &,'-]{2,40}$/, "");
  }
  p.imageUrl ??= meta(html, "og:image") ?? meta(html, "og:image:secure_url") ?? meta(html, "twitter:image");
  p.price ??= toPrice(meta(html, "product:price:amount") ?? meta(html, "og:price:amount") ?? meta(html, "price"));
  p.brand ??= meta(html, "product:brand") ?? meta(html, "og:brand") ?? html.match(/"brand"\s*:\s*\{[^}]*"name"\s*:\s*"([^"]+)"/i)?.[1];
  p.price ??= toPrice(html.match(/"(?:price|currentPrice|salePrice)"\s*:\s*"?\$?(\d+(?:\.\d{1,2})?)/i)?.[1]);
  if (p.title) p.title = decode(p.title).replace(/\s*[|–-]\s*[^|–-]{2,40}$/, "").slice(0, 200);
  if (p.brand) p.brand = decode(p.brand).replace(/^from\s+/i, "").slice(0, 80);
  if (p.imageUrl) p.imageUrl = absolutize(decode(p.imageUrl), url);
  if (p.imageUrl && BAD_IMG.test(p.imageUrl)) p.imageUrl = undefined;
  p.imageUrl ??= bestImageInPage(html, url);
  // Amazon image URLs carry a size suffix (._AC_UL200_SR200,200_); dropping it gives the full-size image.
  if (p.imageUrl && /images\/I\//.test(p.imageUrl)) p.imageUrl = p.imageUrl.replace(/\._[^/]*_\.(jpe?g|png|webp)$/i, ".$1");
  return p;
}

const BAD_IMG = /logo|sprite|icon|favicon|placeholder|badge|banner|flag|payment|swatch/i;

export function absolutize(src: string, base: string): string {
  if (src.startsWith("//")) return `https:${src}`;
  if (src.startsWith("/")) return new URL(src, base).toString();
  return src.replace(/^http:/, "https:");
}

// Last resort when og:image is missing or is the store logo: pick the most product-like image URL on the page.
export function bestImageInPage(html: string, base: string): string | undefined {
  const re = /(?:https?:)?\/\/[^"'\s()\\]+?\.(?:jpe?g|png|webp)(?:\?[^"'\s()\\]*)?/gi;
  const seen = new Set<string>();
  let best: { url: string; score: number } | undefined;
  for (const m of html.matchAll(re)) {
    const u = absolutize(m[0], base);
    if (seen.has(u) || BAD_IMG.test(u)) continue;
    seen.add(u);
    let score = 0;
    if (/product|pdp|\/products\/|\/files\/|images\/I\//i.test(u)) score += 3;
    if (/(\d{3,4})x(\d{3,4})|_(?:SL|AC_SX|AC_SY)\d{3,4}|width=\d{3,4}|w_\d{3,4}/i.test(u)) score += 2;
    if (/thumb|tiny|_small|x50|50x/i.test(u)) score -= 2;
    if (!best || score > best.score) best = { url: u, score };
    if (seen.size > 300) break;
  }
  return best && best.score >= 3 ? best.url : undefined;
}

// Shopify stores expose /products/<handle>.js with clean product data.
export async function shopify(url: string): Promise<Product> {
  const u = new URL(url);
  const m = u.pathname.match(/^(.*\/products\/[^/?#]+)/);
  if (!m) return {};
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), 5000);
  try {
    const r = await fetch(`${u.origin}${m[1]}.js`, { signal: ctrl.signal, headers: { Accept: "application/json" } });
    if (!r.ok) return {};
    const d = await r.json();
    const img = d.featured_image ?? d.images?.[0];
    return {
      title: d.title ? decode(String(d.title)) : undefined,
      brand: d.vendor || undefined,
      price: typeof d.price === "number" ? Math.round(d.price) / 100 : undefined,
      imageUrl: img ? absolutize(String(img), url) : undefined,
    };
  } catch {
    return {};
  } finally {
    clearTimeout(t);
  }
}

export async function fetchHtml(url: string, ms: number): Promise<string | undefined> {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), ms);
  try {
    const r = await fetch(url, {
      signal: ctrl.signal,
      redirect: "follow",
      headers: {
        "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "en-US,en;q=0.9",
      },
    });
    if (!r.ok) return;
    return await r.text();
  } catch {
    return;
  } finally {
    clearTimeout(t);
  }
}


// Readable product name from a link: /p/stanley-40oz-quencher-tumbler/-/A-123 → "stanley 40oz quencher tumbler".
export function slugQuery(url: string): string {
  const u = new URL(url);
  const words = (seg: string) =>
    decodeURIComponent(seg).replace(/\.(html?|aspx?|php)$/i, "").split(/[-_+\s]+/)
      .filter((w) => /[a-z]/i.test(w) && !/^[a-z]?\d{5,}$/i.test(w) && !/^(p|dp|ip|product|products|listing|item|itm|shop|en|us)$/i.test(w));
  let best: string[] = [];
  for (const seg of u.pathname.split("/")) {
    const w = words(seg);
    if (w.length > best.length) best = w;
  }
  return best.length >= 2 ? best.join(" ").toLowerCase().slice(0, 120) : "";
}

// ───────────────────────── Matching Google Shopping results ─────────────────────────
// Resale and marketplace sites list used items, often in other colours. Never take their photo for a new item.
const RESALE = /ebay|poshmark|mercari|depop|thredup|vinted|therealreal|the real real|vestiaire|grailed|tradesy|facebook|etsy|amazon|walmart|aliexpress|temu|shein|wish\.com|kidizen|curtsy|rebag|fashionphile|swap\.com/i;

/** "www.zara.com" / "Zara" / "ZARA US" → "zara". */
export function storeKey(s: string): string {
  return s.toLowerCase().replace(/^https?:\/\//, "").replace(/^(www|m|shop|us|en)\./, "").replace(/\.(com|co|net|org|shop|store)(\.[a-z]{2})?(\/.*)?$|\.[a-z]{2}(\/.*)?$/, "")
    .replace(/\b(us|usa|uk|official|store|shop|online)\b/g, "").replace(/[^a-z0-9]/g, "");
}

/** Whether a Shopping result is sold by the store the link points at. */
export function soldBy(result: { source?: unknown; link?: unknown; product_link?: unknown }, url: string): boolean {
  const want = storeKey(new URL(url).hostname);
  if (!want) return false;
  const source = storeKey(String(result.source ?? ""));
  if (source && (source === want || source.startsWith(want) || want.startsWith(source) && source.length >= 4)) return true;
  for (const l of [result.link, result.product_link]) {
    if (typeof l !== "string") continue;
    try {
      if (storeKey(new URL(l).hostname) === want) return true;
    } catch { /* not a link */ }
  }
  return false;
}

/** Whether a result comes from a resale site or marketplace (unless the link itself is that site). */
export function isResale(result: { source?: unknown }, url: string): boolean {
  const src = String(result.source ?? "");
  return RESALE.test(src) && !RESALE.test(new URL(url).hostname);
}

/** The Shopping result to trust for this link: only one from the same store. Otherwise none. */
export function pickShoppingResult<T extends { source?: unknown; link?: unknown; product_link?: unknown }>(results: T[], url: string): T | undefined {
  return results.find((r) => soldBy(r, url));
}

/** Photo choices for "Change photo": the store's own first, then others, never resale; no repeats. */
export function rankPhotos(
  candidates: { url?: unknown; source?: unknown; link?: unknown; product_link?: unknown; from: string }[],
  pageUrl: string,
  limit = 24,
): { url: string; source: string }[] {
  const seen = new Set<string>();
  const codes = productCodes(pageUrl);
  const scored: { url: string; source: string; score: number; i: number }[] = [];
  candidates.forEach((c, i) => {
    if (typeof c.url !== "string" || !/^https:\/\//.test(c.url) || c.url.length > 2000) return;
    if (BAD_IMG.test(c.url) || isResale(c, pageUrl)) return;
    const key = c.url.replace(/[?#].*$/, "");
    if (seen.has(key)) return;
    seen.add(key);
    const own = c.from === "page" || soldBy(c, pageUrl);
    // A photo named after the product number in the link is almost surely this product.
    const exact = codes.some((code) => c.url!.toString().includes(code));
    scored.push({ url: c.url, source: own ? merchantFrom(pageUrl) : String(c.source ?? "").slice(0, 60) || "Web", score: (own ? 1 : 0) + (exact ? 2 : 0), i });
  });
  scored.sort((a, b) => b.score - a.score || a.i - b.i);
  return scored.slice(0, limit).map(({ url, source }) => ({ url, source }));
}

/** Every product photo a page names: og:image tags and JSON-LD "image" values. */
export function pageImages(html: string, base: string): string[] {
  const out: string[] = [];
  for (const m of html.matchAll(/<meta[^>]+(?:property|name)=["'](?:og:image(?::secure_url)?|twitter:image)["'][^>]*>/gi)) {
    const c = m[0].match(/content=["']([^"']+)["']/i)?.[1];
    if (c) out.push(absolutize(decode(c), base));
  }
  for (const m of html.matchAll(/"image"\s*:\s*(\[[^\]]*\]|"[^"]+")/g)) {
    try {
      const v = JSON.parse(m[1]);
      for (const x of Array.isArray(v) ? v : [v]) {
        const u = typeof x === "string" ? x : typeof x?.url === "string" ? x.url : undefined;
        if (u) out.push(absolutize(u, base));
      }
    } catch { /* not JSON */ }
  }
  return [...new Set(out)].filter((u) => !BAD_IMG.test(u));
}

/** Product numbers in a link: zara.com/…-p03332110.html → ["03332110"]. */
export function productCodes(url: string): string[] {
  return [...new URL(url).pathname.matchAll(/(?:^|[^0-9])(\d{6,14})(?=[^0-9]|$)/g)].map((m) => m[1]);
}

/** A Google Shopping thumbnail: what the SerpAPI fallback saves as a photo. */
export function isShoppingThumb(url: unknown): boolean {
  return typeof url === "string" && /^https:\/\/encrypted-tbn\d\.gstatic\.com\/shopping\b/.test(url);
}
