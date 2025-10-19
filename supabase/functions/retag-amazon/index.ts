import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.75.1';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-admin-session',
};

function isAmazonUrl(url: string): boolean {
  try {
    const urlObj = new URL(url);
    return urlObj.hostname.includes('amazon.');
  } catch {
    return false;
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

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  try {
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    );

    // Verify admin role
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return new Response(JSON.stringify({ error: 'Unauthorized' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const token = authHeader.replace('Bearer ', '');
    const { data: { user }, error: authError } = await supabase.auth.getUser(token);

    if (authError || !user) {
      return new Response(JSON.stringify({ error: 'Unauthorized' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    // Check admin role
    const { data: roleData } = await supabase
      .from('user_roles')
      .select('role')
      .eq('user_id', user.id)
      .eq('role', 'admin')
      .maybeSingle();

    if (!roleData) {
      return new Response(JSON.stringify({ error: 'Admin access required' }), {
        status: 403,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const { dryRun = false } = await req.json();

    // Get current Amazon tag
    const { data: configData } = await supabase
      .from('app_config')
      .select('value')
      .eq('key', 'amazon_associate_tag')
      .maybeSingle();

    const currentTag = configData?.value || 'wishbone05-20';

    // Fetch all items with Amazon URLs
    const { data: items, error: itemsError } = await supabase
      .from('items')
      .select('id, url, canonical_url, merchant')
      .or('merchant.ilike.%amazon%,url.ilike.%amazon%');

    if (itemsError) {
      console.error('Error fetching items:', itemsError);
      return new Response(JSON.stringify({ error: 'Failed to fetch items' }), {
        status: 500,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    let updatedCount = 0;
    const updates = [];

    for (const item of items || []) {
      const urlToUse = item.canonical_url || item.url;
      if (isAmazonUrl(urlToUse)) {
        const newAffiliateUrl = addAmazonTag(urlToUse, currentTag);
        updates.push({ id: item.id, affiliate_url: newAffiliateUrl });
        updatedCount++;
      }
    }

    if (!dryRun && updates.length > 0) {
      // Update items
      for (const update of updates) {
        await supabase
          .from('items')
          .update({ affiliate_url: update.affiliate_url })
          .eq('id', update.id);
      }

      // Update latest_gifts
      const { data: gifts, error: giftsError } = await supabase
        .from('latest_gifts')
        .select('id, product_url, merchant')
        .or('merchant.ilike.%amazon%,product_url.ilike.%amazon%');

      if (!giftsError && gifts) {
        for (const gift of gifts) {
          if (isAmazonUrl(gift.product_url)) {
            const newAffiliateUrl = addAmazonTag(gift.product_url, currentTag);
            await supabase
              .from('latest_gifts')
              .update({ affiliate_url: newAffiliateUrl })
              .eq('id', gift.id);
          }
        }
      }
    }

    console.log(`Retagged ${updatedCount} Amazon items ${dryRun ? '(dry run)' : ''}`);

    return new Response(JSON.stringify({ ok: true, updatedCount, dryRun }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (error) {
    console.error('Error in retag-amazon:', error);
    return new Response(JSON.stringify({ error: String(error) }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});