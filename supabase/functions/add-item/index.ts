import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.75.1';

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

// Amazon URL utilities
function isAmazonUrl(url: string): boolean {
  try {
    const urlObj = new URL(url);
    return urlObj.hostname.includes('amazon.');
  } catch {
    return false;
  }
}

function canonicalizeAmazonUrl(url: string): string {
  try {
    const urlObj = new URL(url);
    
    // Extract ASIN from various Amazon URL formats
    let asin = '';
    
    // Handle /dp/ format
    const dpMatch = urlObj.pathname.match(/\/dp\/([A-Z0-9]{10})/);
    if (dpMatch) {
      asin = dpMatch[1];
    }
    
    // Handle /gp/product/ format
    const gpMatch = urlObj.pathname.match(/\/gp\/product\/([A-Z0-9]{10})/);
    if (gpMatch) {
      asin = gpMatch[1];
    }
    
    if (asin) {
      // Return canonical dp format
      return `https://${urlObj.hostname}/dp/${asin}`;
    }
    
    // If no ASIN found, return cleaned URL without query params
    return `${urlObj.protocol}//${urlObj.hostname}${urlObj.pathname}`;
  } catch {
    return url;
  }
}

function addAmazonTag(canonicalUrl: string, tag: string): string {
  try {
    const url = new URL(canonicalUrl);
    url.searchParams.set('tag', tag);
    return url.toString();
  } catch {
    return canonicalUrl;
  }
}

function getMerchantFromUrl(url: string): string {
  try {
    const urlObj = new URL(url);
    const hostname = urlObj.hostname.replace('www.', '');
    // Title case the hostname
    return hostname.split('.')[0].charAt(0).toUpperCase() + hostname.split('.')[0].slice(1);
  } catch {
    return 'Unknown';
  }
}

// Normalize and clean URL
function normalizeUrl(url: string): string {
  let cleaned = url.trim().replace(/[""]/g, '"');
  
  // Remove tracking params
  const trackingParams = ['utm_', 'fbclid', 'ref_', 'tag', 'psc=1', 'th='];
  try {
    const urlObj = new URL(cleaned.startsWith('http') ? cleaned : `https://${cleaned}`);
    const params = new URLSearchParams(urlObj.search);
    
    for (const [key] of Array.from(params.entries())) {
      if (trackingParams.some(param => key.startsWith(param))) {
        params.delete(key);
      }
    }
    
    urlObj.search = params.toString();
    
    // Canonicalize Amazon URLs
    if (urlObj.hostname.includes('amazon')) {
      const dpMatch = urlObj.pathname.match(/\/dp\/([A-Z0-9]+)/i) || 
                      urlObj.pathname.match(/\/gp\/product\/([A-Z0-9]+)/i);
      if (dpMatch) {
        urlObj.pathname = `/dp/${dpMatch[1]}`;
        urlObj.search = '';
      }
    }
    
    return urlObj.toString();
  } catch {
    return cleaned.startsWith('http') ? cleaned : `https://${cleaned}`;
  }
}

// Parse using SerpAPI (primary method)
async function parseWithSerpAPI(url: string, apiKey: string): Promise<{
  title?: string;
  brand?: string;
  price?: number;
  imageUrl?: string;
}> {
  try {
    console.log('Attempting SerpAPI parse for:', url);
    
    const serpUrl = new URL('https://serpapi.com/search');
    serpUrl.searchParams.set('engine', 'google_product');
    serpUrl.searchParams.set('url', url);
    serpUrl.searchParams.set('api_key', apiKey);
    
    const response = await fetch(serpUrl.toString(), {
      method: 'GET',
      headers: { 'Content-Type': 'application/json' },
    });
    
    if (!response.ok) {
      console.error('SerpAPI request failed:', response.status, response.statusText);
      return {};
    }
    
    const data = await response.json();
    console.log('SerpAPI response received');
    
    // Extract product data from SerpAPI response
    const result: any = {};
    
    if (data.product_results) {
      const product = data.product_results;
      result.title = product.title;
      result.brand = product.brand;
      
      if (product.price) {
        // Handle price string like "$19.99" or "19.99"
        const priceStr = product.price.toString().replace(/[^0-9.]/g, '');
        result.price = parseFloat(priceStr);
      }
      
      result.imageUrl = product.image || product.thumbnail;
    } else if (data.shopping_results?.[0]) {
      const product = data.shopping_results[0];
      result.title = product.title;
      result.brand = product.source;
      
      if (product.price) {
        const priceStr = product.price.toString().replace(/[^0-9.]/g, '');
        result.price = parseFloat(priceStr);
      }
      
      result.imageUrl = product.thumbnail;
    }
    
    console.log('SerpAPI parsed:', { 
      hasTitle: !!result.title, 
      hasBrand: !!result.brand, 
      hasPrice: !!result.price, 
      hasImage: !!result.imageUrl 
    });
    
    return result;
  } catch (error) {
    console.error('SerpAPI parse error:', error);
    return {};
  }
}

// Fallback: Parse using basic HTML scraping
async function parseWithHTMLScraping(url: string): Promise<{
  title?: string;
  brand?: string;
  price?: number;
  imageUrl?: string;
}> {
  try {
    console.log('Attempting HTML scraping parse for:', url);
    
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), 10000);
    
    const response = await fetch(url, {
      signal: controller.signal,
      headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8',
        'Accept-Language': 'en-US,en;q=0.5',
      },
    });
    
    clearTimeout(timeoutId);
    
    if (!response.ok) {
      console.log(`HTML fetch failed: ${response.status}`);
      return {};
    }
    
    const html = await response.text();
    const result: any = {};
    
    // Title - multiple patterns (site-specific first, then general)
    const hostname = new URL(url).hostname.toLowerCase();
    const titlePatterns = [
      // Depop, Etsy, Home Depot, Nordstrom, Ulta
      ...(hostname.includes('depop') ? [/"name":\s*"([^"]{10,200})"/i, /"title":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('etsy') ? [/"title":"([^"]{10,200})"/i, /data-listing-title="([^"]+)"/i] : []),
      ...(hostname.includes('homedepot') ? [/"name":\s*"([^"]{10,200})"/i, /<h1[^>]*class="[^"]*product[^"]*"[^>]*>([^<]+)<\/h1>/i] : []),
      ...(hostname.includes('nordstrom') ? [/"name":\s*"([^"]{10,200})"/i, /<h1[^>]*>([^<]+)<\/h1>/i] : []),
      ...(hostname.includes('ulta') ? [/"name":\s*"([^"]{10,200})"/i, /<h1[^>]*class="[^"]*ProductDetails__title[^"]*"[^>]*>([^<]+)<\/h1>/i] : []),
      // Major retailers
      ...(hostname.includes('walgreens') ? [/"name":\s*"([^"]{10,200})"/i, /<h1[^>]*>([^<]+)<\/h1>/i] : []),
      ...(hostname.includes('wayfair') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('nike') ? [/"title":"([^"]{10,200})"/i, /"name":"([^"]+)"/i] : []),
      ...(hostname.includes('lowes') ? [/"name":"([^"]{10,200})"/i, /data-title="([^"]+)"/i] : []),
      ...(hostname.includes('sephora') ? [/"displayName":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('oldnavy') || hostname.includes('gap') || hostname.includes('bananarepublic') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('macys') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('bedbathandbeyond') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('quince') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('lululemon') ? [/"name":"([^"]{10,200})"/i, /"pdpName":"([^"]+)"/i] : []),
      ...(hostname.includes('victoriassecret') ? [/"name":"([^"]{10,200})"/i, /"productDisplayName":"([^"]+)"/i] : []),
      ...(hostname.includes('chewy') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('adidas') ? [/"name":"([^"]{10,200})"/i, /"displayName":"([^"]+)"/i] : []),
      ...(hostname.includes('dickssportinggoods') || hostname.includes('dsg') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('zara') ? [/"name":"([^"]{10,200})"/i, /"commercialName":"([^"]+)"/i] : []),
      ...(hostname.includes('kohls') ? [/"name":"([^"]{10,200})"/i, /"productTitle":"([^"]+)"/i] : []),
      ...(hostname.includes('hollister') || hostname.includes('abercrombie') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('ikea') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('petsmart') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('ae.com') || hostname.includes('americaneagle') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('aloyoga') ? [/"title":"([^"]{10,200})"/i, /"name":"([^"]+)"/i] : []),
      ...(hostname.includes('michaels') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('hm.com') ? [/"title":"([^"]{10,200})"/i, /"name":"([^"]+)"/i] : []),
      ...(hostname.includes('uniqlo') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('acehardware') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('aeropostale') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('hobbylobby') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('ralphlauren') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('tjmaxx') || hostname.includes('tjx') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('savana') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('dsw') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('shopcider') || hostname.includes('cider') ? [/"title":"([^"]{10,200})"/i, /"name":"([^"]+)"/i] : []),
      ...(hostname.includes('fabletics') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('pacsun') ? [/"name":"([^"]{10,200})"/i, /"productDisplayName":"([^"]+)"/i] : []),
      ...(hostname.includes('jcpenney') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('skims') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('wholefoodsmarket') || hostname.includes('wholefoods') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('garageclothing') || hostname.includes('garage') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('jdsports') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('levi') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('zennioptical') || hostname.includes('zenni') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('carters') || hostname.includes('oshkosh') ? [/"name":"([^"]{10,200})"/i] : []),
      ...(hostname.includes('gymshark') ? [/"title":"([^"]{10,200})"/i, /"name":"([^"]+)"/i] : []),
      ...(hostname.includes('princesspolly') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('bootbarn') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('truereligion') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('pura') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('pandora') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('boohoo') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('asos') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('anthropologie') ? [/"name":"([^"]{10,200})"/i, /"displayName":"([^"]+)"/i] : []),
      ...(hostname.includes('brandymelville') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('thenorthface') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('crocs') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('urbanoutfitters') ? [/"name":"([^"]{10,200})"/i, /"displayName":"([^"]+)"/i] : []),
      ...(hostname.includes('windsorstore') || hostname.includes('windsor') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('on-running') || hostname.includes('on.com') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      ...(hostname.includes('potterybarn') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('revolve') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('puma') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('hottopic') ? [/"name":"([^"]{10,200})"/i, /"productName":"([^"]+)"/i] : []),
      ...(hostname.includes('bloomchic') ? [/"name":"([^"]{10,200})"/i, /"title":"([^"]+)"/i] : []),
      // General patterns
      /property="og:title"[^>]*content="([^"]+)"/i,
      /name="twitter:title"[^>]*content="([^"]+)"/i,
      /<title[^>]*>([^<]+)<\/title>/i,
      /"name":\s*"([^"]{10,200})"/i,
      /"title":\s*"([^"]{10,200})"/i,
    ];
    
    for (const pattern of titlePatterns) {
      const match = html.match(pattern);
      if (match) {
        result.title = match[1]
          .replace(/&quot;/g, '"')
          .replace(/&amp;/g, '&')
          .replace(/&lt;/g, '<')
          .replace(/&gt;/g, '>')
          .replace(/&#39;/g, "'")
          .replace(/&[^;]+;/g, ' ')
          .replace(/\s+/g, ' ')
          .replace(/\s*[-|]\s*[^-|]*$/i, '') // Remove site name suffix
          .trim()
          .slice(0, 200);
        if (result.title.length > 10) break;
      }
    }
    
    // Image - multiple patterns (site-specific first)
    const imagePatterns = [
      // Specific sites
      ...(hostname.includes('depop') ? [/"preview_image_url":"(https?:\/\/[^"]+)"/i, /"picture":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('etsy') ? [/"img_url":"(https?:\/\/[^"]+)"/i, /data-image-url="([^"]+)"/i] : []),
      ...(hostname.includes('homedepot') ? [/"media":\{"image":"(https?:\/\/[^"]+)"/i, /data-hd-image="([^"]+)"/i] : []),
      ...(hostname.includes('nordstrom') ? [/"MediaGalleryImageUrl":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('ulta') ? [/"largeImage":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('wayfair') ? [/"imageUrl":"(https?:\/\/[^"]+)"/i, /"image":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('nike') ? [/"imageUrl":"(https?:\/\/[^"]+)"/i, /"squarishURL":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('sephora') ? [/"image":"(https?:\/\/[^"]+)"/i, /"imageUrl":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('lululemon') ? [/"images":\[{"mainCarousel":{"media":{"split":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('adidas') ? [/"image":"(https?:\/\/[^"]+)"/i, /"imageUrl":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('zara') ? [/"image":"(https?:\/\/[^"]+)"/i, /"xmedia":\[{"datatype":"image","path":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('ikea') ? [/"image":"(https?:\/\/[^"]+)"/i, /"imageUrl":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('hm.com') ? [/"image":"(https?:\/\/[^"]+)"/i, /"images":\["(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('uniqlo') ? [/"image":"(https?:\/\/[^"]+)"/i, /"mainImage":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('gymshark') ? [/"image":"(https?:\/\/[^"]+)"/i, /"src":"(https?:\/\/[^"]+)"/i] : []),
      ...(hostname.includes('revolve') ? [/"image":"(https?:\/\/[^"]+)"/i, /"images":\["(https?:\/\/[^"]+)"/i] : []),
      // General patterns
      /property="og:image"[^>]*content="([^"]+)"/i,
      /name="twitter:image"[^>]*content="([^"]+)"/i,
      /"image":\s*"(https?:\/\/[^"]+)"/i,
      /"imageUrl":\s*"(https?:\/\/[^"]+)"/i,
      /<img[^>]*src="(https?:\/\/[^"]+)"[^>]*(?:data-|class="[^"]*product[^"]*)/i,
    ];
    
    for (const pattern of imagePatterns) {
      const match = html.match(pattern);
      if (match) {
        let imgUrl = match[1];
        // Skip tiny images, logos, icons
        if (!imgUrl.includes('logo') && !imgUrl.includes('icon') && !imgUrl.includes('sprite')) {
          result.imageUrl = imgUrl;
          break;
        }
      }
    }
    
    // Price - enhanced patterns (site-specific first)
    const pricePatterns = [
      // Specific sites
      ...(hostname.includes('depop') ? [/"price_amount":(\d+\.?\d{0,2})/i, /"nationalPrice":"(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('etsy') ? [/"price":(\d+\.?\d{0,2})/i, /"value":(\d+\.?\d{0,2})/i] : []),
      ...(hostname.includes('homedepot') ? [/"price":"(\d+\.?\d{0,2})"/i, /data-price="(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('nordstrom') ? [/"currentPrice":"?(\d+\.?\d{0,2})"?/i] : []),
      ...(hostname.includes('ulta') ? [/"price":"(\d+\.?\d{0,2})"/i, /"salePrice":"(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('wayfair') ? [/"salePrice":(\d+\.?\d{0,2})/i, /"price":(\d+\.?\d{0,2})/i] : []),
      ...(hostname.includes('nike') ? [/"currentPrice":"(\d+\.?\d{0,2})"/i, /"fullPrice":"(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('sephora') ? [/"currentSku":\{"listPrice":"(\d+\.?\d{0,2})"/i, /"price":"(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('lululemon') ? [/"price":"(\d+\.?\d{0,2})"/i, /"priceValue":(\d+\.?\d{0,2})/i] : []),
      ...(hostname.includes('adidas') ? [/"price":"(\d+\.?\d{0,2})"/i, /"salePrice":"(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('zara') ? [/"price":(\d+)/i, /"oldPrice":(\d+)/i] : []),
      ...(hostname.includes('kohls') ? [/"salePrice":"(\d+\.?\d{0,2})"/i, /"regularPrice":"(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('ikea') ? [/"price":"(\d+\.?\d{0,2})"/i, /"priceNumeral":(\d+\.?\d{0,2})/i] : []),
      ...(hostname.includes('hm.com') ? [/"price":"(\d+\.?\d{0,2})"/i, /"value":"(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('uniqlo') ? [/"price":"(\d+\.?\d{0,2})"/i, /"salePrice":"(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('gymshark') ? [/"price":"(\d+\.?\d{0,2})"/i, /"amount":"(\d+\.?\d{0,2})"/i] : []),
      ...(hostname.includes('revolve') ? [/"price":"(\d+\.?\d{0,2})"/i, /"salePrice":"(\d+\.?\d{0,2})"/i] : []),
      // General patterns
      /"price":\s*"?\$?(\d+\.?\d{0,2})\b/i,
      /"currentPrice":\s*"?\$?(\d+\.?\d{0,2})\b/i,
      /property="og:price:amount"[^>]*content="(\d+\.?\d{0,2})"/i,
      /content="price:amount:(\d+\.?\d{0,2})"/i,
      /<span[^>]*class="[^"]*price[^"]*"[^>]*>\$?(\d+\.?\d{0,2})</i,
      /price[":>\s]+\$(\d+\.?\d{0,2})\b/i,
      /\$(\d+\.\d{2})\b/,
    ];
    
    for (const pattern of pricePatterns) {
      const match = html.match(pattern);
      if (match) {
        const price = parseFloat(match[1]);
        if (price > 0 && price < 100000) {
          result.price = price;
          break;
        }
      }
    }
    
    // Brand - multiple patterns
    const brandPatterns = [
      /\"brand\":\s*\{[^}]*\"name\":\s*\"([^"]+)\"/i,
      /\"brand\":\s*\"([^"]+)\"/i,
      /property="og:brand"[^>]*content="([^"]+)"/i,
      /property="product:brand"[^>]*content="([^"]+)"/i,
    ];
    
    for (const pattern of brandPatterns) {
      const match = html.match(pattern);
      if (match) {
        result.brand = match[1].trim();
        break;
      }
    }
    
    // Fallback brand from hostname
    if (!result.brand) {
      try {
        const urlObj = new URL(url);
        const hostname = urlObj.hostname.replace('www.', '').replace('m.', '');
        result.brand = hostname.split('.')[0].charAt(0).toUpperCase() + hostname.split('.')[0].slice(1);
      } catch {}
    }
    
    console.log('HTML scraping parsed:', { 
      hasTitle: !!result.title, 
      hasBrand: !!result.brand, 
      hasPrice: !!result.price, 
      hasImage: !!result.imageUrl 
    });
    
    return result;
  } catch (error) {
    console.error('HTML scraping error:', error);
    return {};
  }
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }

  const requestId = crypto.randomUUID().slice(0, 8);
  console.log(`[${requestId}] New request received`);

  try {
    const { url, listId } = await req.json();
    
    if (!url || !listId) {
      console.log(`[${requestId}] Missing required fields`);
      return new Response(
        JSON.stringify({ error: "URL and listId are required" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    console.log(`[${requestId}] Processing URL: ${url}`);
    
    // Create Supabase client early to fetch config
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const supabase = createClient(supabaseUrl, supabaseKey);
    
    // Get Amazon associate tag from config
    const { data: configData } = await supabase
      .from('app_config')
      .select('value')
      .eq('key', 'amazon_associate_tag')
      .maybeSingle();
    
    const amazonTag = configData?.value || 'wishbone05-20';
    
    // Normalize URL
    const originalUrl = url;
    const normalizedUrl = normalizeUrl(url);
    console.log(`[${requestId}] Normalized URL: ${normalizedUrl}`);
    
    // Process Amazon URLs
    const merchant = getMerchantFromUrl(normalizedUrl);
    let canonicalUrl = normalizedUrl;
    let affiliateUrl = normalizedUrl;
    
    if (isAmazonUrl(normalizedUrl)) {
      canonicalUrl = canonicalizeAmazonUrl(normalizedUrl);
      affiliateUrl = addAmazonTag(canonicalUrl, amazonTag);
      console.log(`[${requestId}] Amazon URL - canonical: ${canonicalUrl}, affiliate: ${affiliateUrl}`);
    }
    
    // Validate URL
    try {
      new URL(normalizedUrl);
    } catch {
      console.log(`[${requestId}] Invalid URL format`);
      return new Response(
        JSON.stringify({ error: "That doesn't look like a product link." }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Try parsing with SerpAPI first
    const serpApiKey = Deno.env.get('SERPAPI_KEY');
    let productData: any = {};
    let adapterUsed = 'none';
    
    if (serpApiKey) {
      console.log(`[${requestId}] Trying SerpAPI...`);
      productData = await parseWithSerpAPI(normalizedUrl, serpApiKey);
      if (productData.title || productData.imageUrl) {
        adapterUsed = 'serpapi';
        console.log(`[${requestId}] SerpAPI successful`);
      }
    } else {
      console.log(`[${requestId}] SerpAPI key not configured`);
    }
    
    // Fallback to HTML scraping if SerpAPI didn't get good data
    if (!productData.title && !productData.imageUrl) {
      console.log(`[${requestId}] Falling back to HTML scraping...`);
      productData = await parseWithHTMLScraping(normalizedUrl);
      if (productData.title || productData.imageUrl) {
        adapterUsed = 'html-scraping';
        console.log(`[${requestId}] HTML scraping successful`);
      }
    }
    
    // Determine if we have enough data
    const status = productData.title || productData.imageUrl ? 'full' : 'partial';
    console.log(`[${requestId}] Parse status: ${status}, adapter: ${adapterUsed}`);
    
    // Save to database
    const { data, error } = await supabase
      .from('items')
      .insert([
        {
          list_id: listId,
          url: normalizedUrl,
          original_url: originalUrl,
          canonical_url: canonicalUrl,
          affiliate_url: affiliateUrl,
          merchant: merchant,
          title: productData.title || null,
          brand: productData.brand || null,
          price: productData.price || null,
          image_url: productData.imageUrl || null,
          status,
        },
      ])
      .select()
      .single();

    if (error) {
      console.error(`[${requestId}] Database error:`, error);
      return new Response(
        JSON.stringify({ error: "Failed to save item" }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    console.log(`[${requestId}] Item saved successfully with ID: ${data.id}`);
    
    // Also insert into latest_gifts for the home page feed
    try {
      await supabase
        .from('latest_gifts')
        .insert({
          title: productData.title || null,
          price: productData.price || null,
          image_url: productData.imageUrl || null,
          merchant: merchant,
          product_url: normalizedUrl,
          affiliate_url: affiliateUrl,
          list_id: listId,
          has_image: !!productData.imageUrl
        });
      console.log(`[${requestId}] Added to latest_gifts feed`);
    } catch (giftError) {
      // Log but don't fail the request if latest_gifts insert fails
      console.error(`[${requestId}] Failed to insert into latest_gifts:`, giftError);
    }
    
    return new Response(
      JSON.stringify({ 
        status, 
        item: data, 
        adapterUsed, 
        reqId: requestId 
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (error) {
    console.error(`[${requestId}] Error:`, error);
    return new Response(
      JSON.stringify({ 
        error: error instanceof Error ? error.message : "Unknown error",
        reqId: requestId 
      }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
