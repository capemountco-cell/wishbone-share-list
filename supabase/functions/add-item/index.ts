import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.75.1';

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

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
    const timeoutId = setTimeout(() => controller.abort(), 8000);
    
    const response = await fetch(url, {
      signal: controller.signal,
      headers: {
        'User-Agent': 'Mozilla/5.0 (compatible; Wishbone/1.0)',
      },
    });
    
    clearTimeout(timeoutId);
    
    if (!response.ok) {
      console.log(`HTML fetch failed: ${response.status}`);
      return {};
    }
    
    const html = await response.text();
    const result: any = {};
    
    // Title
    const titleMatch = html.match(/<title[^>]*>([^<]+)<\/title>/i) ||
                       html.match(/property="og:title"[^>]*content="([^"]+)"/i) ||
                       html.match(/name="title"[^>]*content="([^"]+)"/i);
    if (titleMatch) {
      result.title = titleMatch[1]
        .replace(/&[^;]+;/g, ' ')
        .replace(/\s+/g, ' ')
        .trim()
        .slice(0, 200);
    }
    
    // Image
    const imageMatch = html.match(/property="og:image"[^>]*content="([^"]+)"/i) ||
                       html.match(/name="twitter:image"[^>]*content="([^"]+)"/i);
    if (imageMatch) {
      result.imageUrl = imageMatch[1];
    }
    
    // Price - look for common patterns
    const pricePatterns = [
      /\$(\d+\.?\d{0,2})/,
      /price[":>\s]+\$?(\d+\.?\d{0,2})/i,
      /\"price\":\s*\"?\$?(\d+\.?\d{0,2})/i,
    ];
    
    for (const pattern of pricePatterns) {
      const match = html.match(pattern);
      if (match) {
        result.price = parseFloat(match[1]);
        break;
      }
    }
    
    // Brand
    const brandMatch = html.match(/property="og:site_name"[^>]*content="([^"]+)"/i) ||
                       html.match(/\"brand\"[":>\s]+\"([^"]+)\"/i);
    if (brandMatch) {
      result.brand = brandMatch[1];
    } else {
      // Extract from URL hostname
      try {
        const urlObj = new URL(url);
        const hostname = urlObj.hostname.replace('www.', '');
        result.brand = hostname.split('.')[0];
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
    
    // Normalize URL
    const normalizedUrl = normalizeUrl(url);
    console.log(`[${requestId}] Normalized URL: ${normalizedUrl}`);
    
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
    
    // Create Supabase client
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const supabase = createClient(supabaseUrl, supabaseKey);
    
    // Save to database
    const { data, error } = await supabase
      .from('items')
      .insert([
        {
          list_id: listId,
          url: normalizedUrl,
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
          merchant: productData.brand || null,
          product_url: normalizedUrl,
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
