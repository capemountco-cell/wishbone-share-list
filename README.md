# wishbone-share-list

FULL PROMPT — REBUILD “WISHBONE” (Unified App + All Fixes + Stability Hotfix)




Build a fully functional, mobile-first wishlist app named **Wishbone**. No login anywhere. Users create a list, get an auto-generated PIN + share link/QR, paste product links from any store, and see clean product cards. Implement ALL confirmed updates below (and ONLY these), plus a stability hotfix to avoid blank screens.




────────────────────────────────
A) CORE BEHAVIOR
────────────────────────────────
• No auth/sign-up; never ask users to create accounts.
• “Create New List”:
  - Auto-generate random 6-digit PIN (server-side), persist via Lovable Cloud.
  - Create list and navigate to its List page.
• “Open My List”:
  - Compact modal with masked 6-digit PIN input → loads that list.
• Add Item:
  - Paste any e-commerce URL (Amazon, eBay, Walmart, Target, Revolve, Shopify/Woo/BigC stores).
  - Parse via **SerpAPI** to get title, brand, image, price. Save even if partial.
• Everyone who has the PIN/link can view the same list (real-time sync via Lovable Cloud).
• Absolutely NO simulated data or AI responses.




────────────────────────────────
B) DESIGN SYSTEM (Cream-Luxe)
────────────────────────────────
• Background: **#F1F1F1**
• Text primary: **#0F0F0F**
• Accent buttons: **#B97B89**
• Card pressed state: **#D8D8D8**
• Rounded corners ~16–24px; soft shadows; minimal, elegant UI.




────────────────────────────────
C) HOME (INDEX) — CENTERED HERO
────────────────────────────────
• Vertically/horizontally center entire hero; no scrolling on common mobiles.
• Replace any text “wishbone” with SVG: **/public/wishbone07.svg** as **HeroLogo**
  - Size: 160px (mobile) / 180px (desktop) height, auto width.
  - Click HeroLogo: navigate('/') (do not clear session unless already on list page).
• Buttons:
  - **Create New List** → name (optional) → create → List page.
  - **Open My List** → PIN modal (see Section E).




────────────────────────────────
D) LIST PAGE — HEADER, SORT, GRID
────────────────────────────────
Header (no logo, no divider):
• Left: **PIN badge** “PIN: 123456” (digits bold #0F0F0F; label #8A8A8A).
• Right: **BtnShareList** (icon + “Share”).
• Layout: grid 1fr / auto; align-items:center; padding 12px 16px; border-bottom:none; box-shadow:none.




TotalBar (line above product grid):
• Left: **Total: $X.XX**
• Right: **Sort** (dropdown “Price: High to Low”).
• Typography match:
  - Font family: inherit
  - Size: 16px desktop / 14px mobile
  - Weight: 500
  - Color: #0F0F0F
• Layout: display:flex; justify-content:space-between; align-items:center; gap:16px; margin:8px 0 12px.




Product Cards:
• White background, rounded corners, soft shadow.
• Brand/Title/Price colors: #0F0F0F.
• **Tap targets:** clicking Brand, Title, or Price opens the product URL (same as BtnProductLink).
• Pressed/active background: #D8D8D8.
• Merch label cleanup: remove literal “from ” and Title-Case the brand (e.g., “eBay” → “Ebay”).




────────────────────────────────
E) MODALS — COMPACT & SINGLE CLOSE
────────────────────────────────
Applies to **ModalCreateList**, **ModalEnterPin**, **DialogShare**, any `Modal*`:
• Exactly ONE close (×) button:
  - id: ModalClose; absolute top:12px right:12px; 32×32 hit area; icon 18–20px; aria-label="Close dialog".
  - Disable library auto close if duplicated (e.g., `showCloseButton={false}`).
• Compact spacing: padding ~16–18px; element gaps 10–12px; buttons always visible without scroll.
• Enter PIN modal:
  - Title “Enter Your PIN”, 6-digit masked input, buttons [Back] [Access Wishlist].




────────────────────────────────
F) SHARE DIALOG (QR + PIN)
────────────────────────────────
**DialogShare** styling:
• Rounded corners **24px**; elongated (more vertical padding); soft shadow; background #FFFFFF.
• QR color **#0F0F0F** (black) not orange.
• Fields order:
  1) QR
  2) Share URL (readonly) + Copy Link
  3) **PIN** label + readonly PIN field + **Copy PIN** button
• PIN and Link must be the stored values (never regenerated in dialog).




────────────────────────────────
G) INPUT BAR — REVERT TO CORRECT LAYOUT
────────────────────────────────
Bottom Input Bar (on List page):
• Sticky at viewport bottom within safe area.
• Structure: [ **InputProductURL** placeholder “Paste a link from any site” | **BtnAddProduct** “Paste” ].
• Max width 680px (desktop), full width mobile; centered; **outer margin 16px**, **inner padding 12px**, rounded-xl.
• Subtle shadow; z-index above content but below modals/toasts.
• Mobile keyboard behavior:
  - When keyboard opens, pin just above keyboard (use `env(safe-area-inset-bottom)`).
  - Return to true bottom when keyboard closes.
• Remove any accidental extra bottom padding that pushes the bar up.
• Content grid ends above the **FooterLogo** (no content between logo and bar).




Double-border input fix:




.InputProductURL { border:none; outline:none; box-shadow:none; background:transparent; }
.InputProductURL:focus { outline:none; border:none; box-shadow: inset 0 0 0 1px #B97C88; }
.InputContainer { border:1px solid #E0E0E0; border-radius:12px; background:#FAFAFA; }




────────────────────────────────
H) FOOTER LOGO — NAVIGATION
────────────────────────────────
**FooterLogo** (global):
• Asset: **/public/wishbone07.svg**, SVG only (no PNG or text fallbacks).
• Size: 112px (mobile) / 128px (desktop) height; centered; margin-top/bottom 12px.
• OnClick: **clear session/PIN/list state** then `navigate('/')`. (Acts as a Home button.)




────────────────────────────────
I) PRODUCT ADD — SERPAPI HOTFIX
────────────────────────────────
Front-End normalization:
• Trim/clean URL; replace smart quotes; strip tracking params (utm_*, fbclid, ref_, tag, ?psc=1, &th=*).
• Prepend `https://` if missing.
• Canonicalize Amazon → dp/ASIN format (map /gp/product/… when present).
• Accept http/https & mobile subdomains.




Front-End UX:
• Disable BtnAddProduct + show spinner while adding.
• Toasts:
  - E_URL_INVALID → “That doesn’t look like a product link.”
  - E_PARSE_TIMEOUT → “That site was slow. Saved link; details may load shortly.”
  - E_PARSE_BLOCKED → “Store blocked previews. Link saved; tap to refresh later.”
  - E_SERPAPI_LIMIT → “Search quota hit. Try again later.”
  - E_UNKNOWN → “Couldn’t add right now. Try again.”
• On PARTIAL save: render placeholder image + “Loading details…” badge; auto refresh when background job fills fields.




Back-End `/api/items.add`:
• Repeat normalization/stripping; accept mobile hosts.
• Adapter chain (timeout-bounded):
  1) SerpAPI
  2) Site parsers (Amazon/Walmart/Target/Revolve/Shopify/Woo/BigC)
  3) Generic JSON-LD / OG tags
  4) Headless HTML (Chromium) — HTML timeout 6s; Headless 10s; total cap ≤12s; retry once after 700ms on ≥500/<10KB/timeout.
• Amazon parsing: `#productTitle`, `.a-offscreen` in price blocks, `#priceblock_*`, `data-old-hires`, `data-a-dynamic-image` (safe JSON parse).
• Revolve parsing: `h1[itemprop="name"]`, `meta[property="og:image"]`, `[data-testid="pdp-price"]`.
• Save policy:
  - Save FULL if title/image present; price optional.
  - If missing title & image but URL valid → save **PARTIAL** (with placeholder image) + enqueue background refresh job.
  - Response: `{ status:'full'|'partial', item:{...}, adapterUsed, retries, reqId }`.
• Logging: `{ url, canonicalUrl, host, adapterUsed, durationMs, retries, status, reqId }`.




────────────────────────────────
J) GLOBAL STABILITY HOTFIX (Blank Screen)
────────────────────────────────
Error Boundary:
• Wrap app with **AppErrorBoundary**; fallback UI:
  - Title “Wishbone”
  - Text “Something went wrong. Reload or try again.”
  - Buttons: [Reload] [Go Home]
• Console log errors in dev; add `/health` endpoint returning `{ ok:true, version, time }`.




Routing:
• Ensure route “/” renders Home; wildcard “*” redirects to “/”.
• Root mounts exactly once (no double createRoot issues).




Null Guards:
• Header: if PIN missing, render “PIN: ——”.
• TotalBar: default totals $0.00; items = [].
• DialogShare: if link or PIN missing, disable copy buttons gracefully.
• ProductCard: placeholder image/title/brand/price if missing; disabled link if no URL.




Analytics safety:
• Load GA/PostHog non-blocking (defer or after mount) and wrap init in try/catch so failures never crash UI.




CSS sanity:
• Ensure `html, body, #root { height:100%; }`, `body { background:#F1F1F1; overflow-x:hidden; }`.
• Verify Bottom Input Bar isn’t overlaying the full viewport; confirm proper z-index.




────────────────────────────────
K) ANALYTICS (INJECT ONCE)
────────────────────────────────
Google Analytics (in <head>):
<script async src="https://www.googletagmanager.com/gtag/js?id=G-LGRFCYBJ9T"></script>
<script>
  window.dataLayer = window.dataLayer || [];
  function gtag(){dataLayer.push(arguments);}
  gtag('js', new Date());
  gtag('config', 'G-LGRFCYBJ9T');
</script>




PostHog (before </body>):
<script>
!function(t,e){var o,n,p,r;e.__SV||(window.posthog&&window.posthog.__loaded)||(window.posthog=e,e._i=[],e.init=function(i,s,a){function g(t,e){var o=e.split(".");2==o.length&&(t=t[o[0]],e=o[1]),t[e]=function(){t.push([e].concat(Array.prototype.slice.call(arguments,0)))}}(p=t.createElement("script")).type="text/javascript",p.crossOrigin="anonymous",p.async=!0,p.src=s.api_host.replace(".i.posthog.com","-assets.i.posthog.com")+"/static/array.js",(r=t.getElementsByTagName("script")[0]).parentNode.insertBefore(p,r);var u=e;for(void 0!==a?u=e[a]=[]:a="posthog",u.people=u.people||[],u.toString=function(t){var e="posthog";return"posthog"!==a&&(e+="."+a),t||(e+=" (stub)"),e},u.people.toString=function(){return u.toString(1)+".people (stub)"},o="init hi $r kr ui wr Er capture Ri calculateEventProperties Ir register register_once register_for_session unregister unregister_for_session Fr getFeatureFlag getFeatureFlagPayload isFeatureEnabled reloadFeatureFlags updateEarlyAccessFeatureEnrollment getEarlyAccessFeatures on onFeatureFlags onSurveysLoaded onSessionId getSurveys getActiveMatchingSurveys renderSurvey displaySurvey canRenderSurvey canRenderSurveyAsync identify setPersonProperties group resetGroups setPersonPropertiesForFlags resetGroupPropertiesForFlags reset get_distinct_id getGroups get_session_id get_session_replay_url alias set_config startSessionRecording stopSessionRecording sessionRecordingStarted captureException loadToolbar get_property getSessionProperty Cr Tr createPersonProfile Or yr Mr opt_in_capturing opt_out_capturing has_opted_in_capturing has_opted_out_capturing get_explicit_consent_status is_capturing clear_opt_in_out_capturing Pr debug L Rr getPageViewId captureTraceFeedback captureTraceMetric gr".split(" "),n=0;n<o.length;n++)g(u,o[n]);e._i.push([i,s,a])},e.__SV=1)}(document,window.posthog||[]);
posthog.init('phc_T9Mw0vKxrYQz1I1z0G0DoUpSNFZWwd79JD2Dby2BKGU', {
  api_host: 'https://us.i.posthog.com',
  defaults: '2025-05-24',
  person_profiles: 'identified_only',
})
</script>




────────────────────────────────
L) QA CHECKLIST
────────────────────────────────
✅ Home hero centered w/ SVG HeroLogo; no text logo remnants  
✅ Header shows PIN left, Share right; no divider; typography of “Total” matches Sort  
✅ Product cards: links on brand/title/price; pressed color #D8D8D8; brand cleaned  
✅ Bottom Input Bar sticky at true bottom; keyboard/safe-area aware; single-border input  
✅ Share dialog rounded; black QR; includes PIN field + Copy PIN  
✅ Single close icon in every modal; compact spacing  
✅ FooterLogo (SVG) clickable → clears session and returns home  
✅ URL add never hard-fails: FULL or PARTIAL save + background refresh; meaningful toasts  
✅ No blank screen; ErrorBoundary fallback works; analytics non-blocking; null guards in place




END BUILD

This project was built with [Lovable](https://lovable.dev).

**Live app**: https://wishbone-share-list.lovable.app

## Build with Lovable

Continue developing this project in the [Lovable editor](https://lovable.dev/projects/eafccff9-e671-4a86-a051-e352ad278cd4).

- **Ship faster**: describe what you want to build and Lovable handles the code.
- **Stay in sync**: every change made in Lovable is committed straight to this repository.
- **Full ownership**: this code is yours. Push to `main` on GitHub and your changes sync back into Lovable, ready for your next prompt.

## Development

Prefer working locally? You need Node.js and npm — [install with nvm](https://github.com/nvm-sh/nvm#installing-and-updating).

```sh
git clone <this-repository-url>
cd <repository-name>
npm i
npm run dev
```

---

## Wishbone for iPhone (native app)

The `ios/` folder holds a native SwiftUI app (iOS 17+). It is device-first: no account, every wishlist is
saved on the phone. Sharing a list is optional and gives it a 6-digit PIN + QR code; "Open a shared list" is in Settings.
Paste text with many links (for example a Safari selection) and each link is imported as its own item;
the list menu also has **Import Links…**.
The **Wishbone share extension** (`ios/WishboneShare`) adds Wishbone to the share sheet: share a product page from
Safari or a shopping app, pick a list, and the app imports it next time it opens. The two talk through the App Group
`group.com.capemount.wishbone`; if a signing setup drops the App Group, the extension opens the app with a
`wishbone://import?url=…` link instead.

- **Project:** generated by [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `ios/project.yml`
  (`cd ios && xcodegen generate`).
- **Server:** `supabase/functions/wishbone-api` (Supabase project *fillsign*, tables prefixed `wb_`, service role only).
  The app only holds the publishable key. Deploy with `scripts/deploy-api.sh`. Optional secret: `SERPAPI_API_KEY`
  (or `SERPAPI_KEY`), used to fill in product details for stores that block page reads.
- **CI:** `.github/workflows/ios.yml` runs the server parser tests (Deno) and the app unit tests, then builds an
  unsigned Release `Wishbone.ipa` (artifact *Wishbone-ipa*) for sideloading with Sideloadly/AltStore.

## Wishbone on the web (matches the iPhone app)

The website at `/` is the same app as the iPhone app, built from `src/wb/` (a port of `ios/Wishbone`):
Home with **Lists / New list / Friends**, list pages with the summary card, note, sort chips and gift grid,
and the same sheets (share with PIN + QR, open a friend's list, add many, gift details, change photo, edit, settings).

- **Saved in the browser:** lists live in `localStorage` (no account), like the app keeps them on the phone.
- **Same server as the app:** it calls `supabase/functions/wishbone-api`, so a PIN shared from the iPhone app opens on the web, and the other way round.
- **Share links:** `/list/123456` opens a shared list by its PIN. Older `/list/<uuid>` links from the previous web app still open the old page.
- **Web differences:** Remind adds the reminder to your calendar (an `.ics` file) instead of a phone notification; Paste asks the browser for clipboard access; there is no share-sheet extension.
