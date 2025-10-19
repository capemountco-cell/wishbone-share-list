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

// Parse product data from URL using simple fetch
async function parseProduct(url: string): Promise<{
  title?: string;
  brand?: string;
  price?: number;
  imageUrl?: string;
}> {
  try {
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), 10000);
    
    const response = await fetch(url, {
      signal: controller.signal,
      headers: {
        'User-Agent': 'Mozilla/5.0 (compatible; Wishbone/1.0)',
      },
    });
    
    clearTimeout(timeoutId);
    
    if (!response.ok) {
      console.log(`Failed to fetch: ${response.status}`);
      return {};
    }
    
    const html = await response.text();
    
    // Extract data using basic patterns
    const result: any = {};
    
    // Title
    const titleMatch = html.match(/<title[^>]*>([^<]+)<\/title>/i) ||
                       html.match(/property="og:title"[^>]*content="([^"]+)"/i) ||
                       html.match(/name="title"[^>]*content="([^"]+)"/i);
    if (titleMatch) {
      result.title = titleMatch[1].replace(/&[^;]+;/g, ' ').trim().slice(0, 200);
    }
    
    // Image
    const imageMatch = html.match(/property="og:image"[^>]*content="([^"]+)"/i) ||
                       html.match(/name="twitter:image"[^>]*content="([^"]+)"/i);
    if (imageMatch) {
      result.imageUrl = imageMatch[1];
    }
    
    // Price - look for common patterns
    const priceMatch = html.match(/\$(\d+\.?\d{0,2})/);
    if (priceMatch) {
      result.price = parseFloat(priceMatch[1]);
    }
    
    // Brand
    const brandMatch = html.match(/property="og:site_name"[^>]*content="([^"]+)"/i);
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
    
    return result;
  } catch (error) {
    console.error('Parse error:', error);
    return {};
  }
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }

  try {
    const { url, listId } = await req.json();
    
    if (!url || !listId) {
      return new Response(
        JSON.stringify({ error: "URL and listId are required" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Normalize URL
    const normalizedUrl = normalizeUrl(url);
    
    // Validate URL
    try {
      new URL(normalizedUrl);
    } catch {
      return new Response(
        JSON.stringify({ error: "That doesn't look like a product link." }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Parse product data
    const productData = await parseProduct(normalizedUrl);
    
    // Determine if we have enough data
    const status = productData.title || productData.imageUrl ? 'full' : 'partial';
    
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
      console.error('Database error:', error);
      return new Response(
        JSON.stringify({ error: "Failed to save item" }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    return new Response(
      JSON.stringify({ status, item: data }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (error) {
    console.error('Error:', error);
    return new Response(
      JSON.stringify({ error: error instanceof Error ? error.message : "Unknown error" }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
