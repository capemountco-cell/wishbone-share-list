import { useEffect, useState } from 'react';
import { supabase } from '@/integrations/supabase/client';
import { LatestGiftCard } from './LatestGiftCard';

interface LatestGift {
  id: string;
  title?: string;
  price?: number;
  image_url?: string;
  merchant?: string;
  product_url: string;
  affiliate_url?: string;
  has_image: boolean;
  added_at: string;
}

export const LatestGiftsFeed = () => {
  const [gifts, setGifts] = useState<LatestGift[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    fetchLatestGifts();

    // Subscribe to real-time updates
    const channel = supabase
      .channel('latest-gifts-changes')
      .on(
        'postgres_changes',
        {
          event: 'INSERT',
          schema: 'public',
          table: 'latest_gifts'
        },
        (payload) => {
          const newGift = payload.new as LatestGift;
          setGifts(prev => [newGift, ...prev].slice(0, 20));
        }
      )
      .subscribe();

    return () => {
      supabase.removeChannel(channel);
    };
  }, []);

  const fetchLatestGifts = async () => {
    try {
      const { data, error } = await supabase
        .from('latest_gifts')
        .select('*')
        .order('added_at', { ascending: false })
        .limit(20);

      if (error) throw error;
      setGifts(data || []);
    } catch (error) {
      console.error('Error fetching latest gifts:', error);
    } finally {
      setLoading(false);
    }
  };

  if (loading) {
    return (
      <div className="w-full max-w-[680px] mx-auto px-4 mb-24">
        <h2 className="text-2xl md:text-3xl font-bold text-center mb-8">
          Latest Gift Ideas
        </h2>
        <div className="grid grid-cols-2 gap-4">
          {[1, 2, 3, 4].map(i => (
            <div 
              key={i} 
              className="bg-card rounded-2xl h-64 animate-pulse"
              style={{ border: '1px solid hsl(var(--border))' }}
            />
          ))}
        </div>
      </div>
    );
  }

  if (gifts.length === 0) {
    return (
      <div className="w-full max-w-[680px] mx-auto px-4 mb-24">
        <h2 className="text-2xl md:text-3xl font-bold text-center mb-8">
          Latest Gift Ideas
        </h2>
        <p className="text-center text-muted-foreground">
          No gift ideas yet. Start adding products to see them here!
        </p>
      </div>
    );
  }

  return (
    <div className="w-full max-w-[680px] mx-auto px-4 mb-24">
      <h2 className="text-2xl md:text-3xl font-bold text-center mb-8">
        Latest Gift Ideas
      </h2>
      <div className="grid grid-cols-2 gap-4">
        {gifts.map(gift => (
          <LatestGiftCard
            key={gift.id}
            id={gift.id}
            title={gift.title}
            price={gift.price}
            imageUrl={gift.image_url}
            merchant={gift.merchant}
            productUrl={gift.product_url}
            affiliateUrl={gift.affiliate_url}
            hasImage={gift.has_image}
          />
        ))}
      </div>
    </div>
  );
};
