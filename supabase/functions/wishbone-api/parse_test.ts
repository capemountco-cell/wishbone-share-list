import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import { affiliate, bestImageInPage, merchantFrom, normalizeUrl, parseHtml, slugQuery, toPrice } from "./parse.ts";

Deno.test("normalizeUrl strips tracking params and adds https", () => {
  assertEquals(
    normalizeUrl("shop.example.com/products/mug?utm_source=ig&fbclid=abc&color=red#reviews"),
    "https://shop.example.com/products/mug?color=red",
  );
});

Deno.test("normalizeUrl removes smart quotes and spaces", () => {
  assertEquals(normalizeUrl(" “https://www.rei.com/product/1” "), "https://www.rei.com/product/1");
});

Deno.test("normalizeUrl canonicalizes Amazon links to /dp/ASIN", () => {
  assertEquals(
    normalizeUrl("https://www.amazon.com/Some-Thing/gp/product/b0bshf7whw/ref=sr_1_1?psc=1&tag=other-20"),
    "https://www.amazon.com/dp/B0BSHF7WHW",
  );
});

Deno.test("normalizeUrl rejects text that is not a link", () => {
  assertThrows(() => normalizeUrl("hello"));
});

Deno.test("merchantFrom title-cases the store name", () => {
  assertEquals(merchantFrom("https://m.ebay.com/itm/1"), "Ebay");
  assertEquals(merchantFrom("https://www.revolve.com/x"), "Revolve");
});

Deno.test("affiliate tags Amazon only", () => {
  assertEquals(affiliate("https://www.amazon.com/dp/B0BSHF7WHW", "wb-20"), "https://www.amazon.com/dp/B0BSHF7WHW?tag=wb-20");
  assertEquals(affiliate("https://www.target.com/p/x", "wb-20"), "https://www.target.com/p/x");
});

Deno.test("toPrice parses currency strings", () => {
  assertEquals(toPrice("$1,299.50"), 1299.5);
  assertEquals(toPrice("0"), undefined);
  assertEquals(toPrice(undefined), undefined);
});

Deno.test("parseHtml prefers JSON-LD product data", () => {
  const html = `<html><head><meta property="og:image" content="https://cdn.x.com/logo.png">
  <script type="application/ld+json">{"@context":"https://schema.org","@graph":[{"@type":"WebPage"},
  {"@type":"Product","name":"Linen Shirt &amp; Tie","brand":{"@type":"Brand","name":"Quince"},
  "image":["https://cdn.x.com/p/shirt-1200x1200.jpg"],"offers":[{"@type":"Offer","price":"49.90"}]}]}</script></head></html>`;
  const p = parseHtml(html, "https://www.quince.com/p/shirt");
  assertEquals(p.title, "Linen Shirt & Tie");
  assertEquals(p.brand, "Quince");
  assertEquals(p.price, 49.9);
  assertEquals(p.imageUrl, "https://cdn.x.com/p/shirt-1200x1200.jpg");
});

Deno.test("parseHtml falls back to Open Graph tags and drops logos", () => {
  const html = `<title>Cozy Throw Blanket | Home Store</title>
  <meta content="https://img.store.com/logo-seo.jpg" property="og:image">
  <meta property="product:price:amount" content="89.00">
  <img src="//img.store.com/files/throw-blanket_2000x2000.jpg">`;
  const p = parseHtml(html, "https://www.store.com/products/throw");
  assertEquals(p.title, "Cozy Throw Blanket");
  assertEquals(p.price, 89);
  assertEquals(p.imageUrl, "https://img.store.com/files/throw-blanket_2000x2000.jpg");
});

Deno.test("parseHtml cleans Amazon titles and image sizes", () => {
  const html = `<meta name="title" content="x"><meta property="og:title" content="Amazon.com: Kindle Paperwhite 16GB : Electronics">
  <img src="https://m.media-amazon.com/images/I/61abc._AC_UL200_SR200,200_.jpg" class="product">`;
  const p = parseHtml(html, "https://www.amazon.com/dp/B0CFPJYX7P");
  assertEquals(p.title, "Kindle Paperwhite 16GB");
  assertEquals(p.imageUrl, "https://m.media-amazon.com/images/I/61abc.jpg");
});

Deno.test("bestImageInPage ignores icons and needs a product-like image", () => {
  assertEquals(bestImageInPage(`<img src="https://a.com/icon-cart.png"><img src="https://a.com/x.jpg">`, "https://a.com"), undefined);
});

Deno.test("slugQuery reads the product name from a link", () => {
  assertEquals(slugQuery("https://www.target.com/p/stanley-40oz-quencher-h2-0-flowstate-tumbler/-/A-88843591"), "stanley 40oz quencher h2 flowstate tumbler");
  assertEquals(slugQuery("https://www.etsy.com/listing/1234567890/personalized-leather-wallet"), "personalized leather wallet");
  assertEquals(slugQuery("https://www.amazon.com/dp/B0D1XD1ZV3"), "");
});

import { isResale, isShoppingThumb, pageImages, pickShoppingResult, productCodes, rankPhotos, soldBy, storeKey } from "./parse.ts";

Deno.test("storeKey reduces hosts and seller names to the same key", () => {
  assertEquals(storeKey("www.zara.com"), "zara");
  assertEquals(storeKey("ZARA US"), "zara");
  assertEquals(storeKey("www2.hm.com".replace("www2.", "")), "hm");
  assertEquals(storeKey("H&M"), "hm");
  assertEquals(storeKey("Nordstrom"), "nordstrom");
});

Deno.test("soldBy matches the store by seller name or link", () => {
  const url = "https://www.zara.com/us/en/ribbed-knit-sweater-p03332110.html";
  assertEquals(soldBy({ source: "Zara" }, url), true);
  assertEquals(soldBy({ source: "ZARA US" }, url), true);
  assertEquals(soldBy({ source: "Shopping site", link: "https://www.zara.com/us/en/x.html" }, url), true);
  assertEquals(soldBy({ source: "eBay" }, url), false);
  assertEquals(soldBy({ source: "Poshmark" }, url), false);
  assertEquals(soldBy({ source: "Old Navy" }, "https://oldnavy.gap.com/browse/product.do?pid=1"), true);
});

Deno.test("pickShoppingResult takes only the same store, never the first stranger", () => {
  const url = "https://www.zara.com/us/en/ribbed-knit-sweater-p03332110.html";
  const results = [{ source: "eBay", thumbnail: "a" }, { source: "Poshmark", thumbnail: "b" }];
  assertEquals(pickShoppingResult(results, url), undefined);
  const withZara = [...results, { source: "Zara", thumbnail: "z" }];
  assertEquals(pickShoppingResult(withZara, url)?.thumbnail, "z");
});

Deno.test("isResale flags resale sites unless the link is that site", () => {
  assertEquals(isResale({ source: "Poshmark" }, "https://www.zara.com/x"), true);
  assertEquals(isResale({ source: "eBay - seller123" }, "https://www.zara.com/x"), true);
  assertEquals(isResale({ source: "eBay" }, "https://www.ebay.com/itm/1"), false);
  assertEquals(isResale({ source: "Nordstrom" }, "https://www.zara.com/x"), false);
});

Deno.test("rankPhotos puts the store's own photos first, drops resale and repeats", () => {
  const url = "https://www.zara.com/us/en/sweater-p1.html";
  const out = rankPhotos([
    { url: "https://img.example.com/other.jpg", source: "Nordstrom", from: "shopping" },
    { url: "https://img.ebay.com/used.jpg", source: "eBay", from: "shopping" },
    { url: "https://static.zara.net/photos/1.jpg?ts=1", from: "page" },
    { url: "https://static.zara.net/photos/1.jpg?ts=2", from: "page" },
    { url: "https://static.zara.net/photos/2.jpg", source: "Zara", from: "images" },
    { url: "http://insecure.example.com/a.jpg", source: "Zara", from: "images" },
    { url: "https://static.zara.net/logo.png", from: "page" },
  ], url);
  assertEquals(out.map((p) => p.url), [
    "https://static.zara.net/photos/1.jpg?ts=1",
    "https://static.zara.net/photos/2.jpg",
    "https://img.example.com/other.jpg",
  ]);
  assertEquals(out[0].source, "Zara");
  assertEquals(out[2].source, "Nordstrom");
});

Deno.test("pageImages collects og:image and JSON-LD images", () => {
  const html = `<meta property="og:image" content="https://cdn.shop.com/a.jpg">
    <script type="application/ld+json">{"@type":"Product","image":["https://cdn.shop.com/b.jpg","/c.jpg"]}</script>
    <meta property="og:image" content="https://cdn.shop.com/logo.png">`;
  assertEquals(pageImages(html, "https://shop.com/p/1"), ["https://cdn.shop.com/a.jpg", "https://cdn.shop.com/b.jpg", "https://shop.com/c.jpg"]);
});

Deno.test("productCodes finds the product number and photos with it rank first", () => {
  const url = "https://www.zara.com/us/en/ribbed-knit-sweater-p03332110.html";
  assertEquals(productCodes(url), ["03332110"]);
  const out = rankPhotos([
    { url: "https://static.zara.net/a/09325301110-p.jpg", from: "page" },
    { url: "https://static.zara.net/a/03332110800-p.jpg", source: "Zara", from: "images" },
  ], url);
  assertEquals(out[0].url, "https://static.zara.net/a/03332110800-p.jpg");
});

Deno.test("isShoppingThumb spots photos from the Shopping fallback", () => {
  assertEquals(isShoppingThumb("https://encrypted-tbn2.gstatic.com/shopping?q=tbn:ANd9Gc"), true);
  assertEquals(isShoppingThumb("https://static.zara.net/photos/1.jpg"), false);
  assertEquals(isShoppingThumb(null), false);
});
