import React, { useEffect, useState } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { ListHeader } from '@/components/ListHeader';
import { TotalBar } from '@/components/TotalBar';
import { ProductCard } from '@/components/ProductCard';
import { InputBar } from '@/components/InputBar';
import { DialogShare } from '@/components/DialogShare';
import { FooterLogo } from '@/components/FooterLogo';
import { supabase } from '@/integrations/supabase/client';
import { toast } from 'sonner';

interface Item {
  id: string;
  url: string;
  affiliate_url?: string;
  merchant?: string;
  title?: string;
  brand?: string;
  price?: number;
  image_url?: string;
  status?: 'full' | 'partial';
}

interface List {
  id: string;
  pin: string;
  name?: string;
}

const List = () => {
  const { id } = useParams();
  const navigate = useNavigate();
  const [list, setList] = useState<List | null>(null);
  const [items, setItems] = useState<Item[]>([]);
  const [sortOrder, setSortOrder] = useState<'high-to-low' | 'low-to-high'>('high-to-low');
  const [showShareDialog, setShowShareDialog] = useState(false);
  const [isAdding, setIsAdding] = useState(false);
  const [optimisticItems, setOptimisticItems] = useState<string[]>([]); // Track temp IDs

  // Load list data
  useEffect(() => {
    if (!id) return;

    const loadList = async () => {
      const { data: listData, error: listError } = await supabase
        .from('lists')
        .select('*')
        .eq('id', id)
        .single();

      if (listError || !listData) {
        toast.error('List not found', { duration: 1200 });
        navigate('/');
        return;
      }

      setList(listData);

      // Store in session if not already
      if (!sessionStorage.getItem('wishbone_pin')) {
        sessionStorage.setItem('wishbone_pin', listData.pin);
        sessionStorage.setItem('wishbone_list_id', listData.id);
      }
    };

    loadList();

    // Subscribe to real-time changes
    const channel = supabase
      .channel('list-items')
      .on(
        'postgres_changes',
        {
          event: '*',
          schema: 'public',
          table: 'items',
          filter: `list_id=eq.${id}`,
        },
        () => {
          loadItems();
        }
      )
      .subscribe();

    return () => {
      supabase.removeChannel(channel);
    };
  }, [id, navigate]);

  // Load items - defined before useEffect so it's in scope for real-time subscription
  const loadItems = React.useCallback(async () => {
    if (!id) return;

    const { data, error } = await supabase
      .from('items')
      .select('*')
      .eq('list_id', id)
      .order('created_at', { ascending: false });

    if (!error && data) {
      const mappedItems: Item[] = data.map(item => ({
        id: item.id,
        url: item.url,
        affiliate_url: item.affiliate_url || undefined,
        merchant: item.merchant || undefined,
        title: item.title || undefined,
        brand: item.brand || undefined,
        price: item.price ? Number(item.price) : undefined,
        image_url: item.image_url || undefined,
        status: (item.status === 'full' || item.status === 'partial') ? item.status : 'full',
      }));
      setItems(mappedItems);
    }
  }, [id]);

  useEffect(() => {
    loadItems();
  }, [loadItems]);

  // Calculate total
  const total = items.reduce((sum, item) => sum + (item.price || 0), 0);

  // Sort items - always show newest first, then by price within same time
  const sortedItems = [...items].sort((a, b) => {
    // Sort by price only, items already come from DB sorted by created_at desc
    const priceA = a.price || 0;
    const priceB = b.price || 0;
    return sortOrder === 'high-to-low' ? priceB - priceA : priceA - priceB;
  });

  // Add item
  const handleAddItem = async (url: string) => {
    if (!id) return;
    
    setIsAdding(true);
    
    // Optimistic update
    const tempId = `temp_${crypto.randomUUID()}`;
    const tempItem: Item = {
      id: tempId,
      url,
      title: 'Parsing...',
      status: 'partial',
    };
    setItems(prev => [tempItem, ...prev]);
    setOptimisticItems(prev => [...prev, tempId]);
    
    try {
      const response = await fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/add-item`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY}`,
        },
        body: JSON.stringify({ url, listId: id }),
      });

      const result = await response.json();

      if (!response.ok) {
        if (response.status === 429) {
          toast.error('Rate limits exceeded, please try again later.', { duration: 1200 });
        } else if (response.status === 402) {
          toast.error('Payment required, please add funds to your workspace.', { duration: 1200 });
        } else {
          toast.error(result.error || "Couldn't add right now. Try again.", { duration: 1200 });
        }
        return;
      }

      // Remove temp item
      setOptimisticItems(prev => prev.filter(tid => tid !== tempId));
      
      if (result.status === 'partial') {
        toast.info("Link saved; details may load shortly.", { duration: 1200 });
      } else {
        toast.success('Item added successfully!', { duration: 1200 });
      }
      
      // Force reload to get the actual item
      await loadItems();
    } catch (error) {
      console.error('Error adding item:', error);
      // Remove temp item on error
      setItems(prev => prev.filter(item => item.id !== tempId));
      setOptimisticItems(prev => prev.filter(tid => tid !== tempId));
      toast.error("Couldn't add right now. Try again.", { duration: 1200 });
    } finally {
      setIsAdding(false);
    }
  };

  // Delete item
  const handleDeleteItem = async (itemId: string) => {
    // Optimistic delete - remove from UI immediately
    const deletedItem = items.find(item => item.id === itemId);
    setItems(prev => prev.filter(item => item.id !== itemId));
    
    const { error } = await supabase
      .from('items')
      .delete()
      .eq('id', itemId);

    if (error) {
      // Restore item on error
      if (deletedItem) {
        setItems(prev => [deletedItem, ...prev]);
      }
      toast.error('Failed to delete item', { duration: 1200 });
    } else {
      toast.success('Item deleted', { duration: 1200 });
    }
  };

  // Clear session and go home
  const handleClearSession = () => {
    sessionStorage.removeItem('wishbone_pin');
    sessionStorage.removeItem('wishbone_list_id');
  };

  const shareUrl = `${window.location.origin}/list/${id}`;

  return (
    <div className="min-h-screen bg-background pb-32">
      {/* Header */}
      <div className="animate-fade-in">
        <ListHeader
          pin={list?.pin || '------'}
          onShare={() => setShowShareDialog(true)}
        />
      </div>

      {/* Total Bar */}
      <div className="animate-fade-in" style={{ animationDelay: '100ms' }}>
        <TotalBar
          total={total}
          sortOrder={sortOrder}
          onSortChange={setSortOrder}
        />
      </div>

      {/* Product Grid */}
      <div className="px-3 pb-24 animate-fade-in" style={{ animationDelay: '200ms' }}>
        {sortedItems.length === 0 ? (
          <div className="text-center py-16 text-muted-foreground">
            <p className="text-lg">No items yet</p>
            <p className="text-sm mt-2">Paste a product link below to get started</p>
          </div>
        ) : (
          <div className="grid grid-cols-2 md:grid-cols-3 gap-x-3 gap-y-3.5 max-w-[680px] mx-auto">
            {sortedItems.map((item) => (
              <ProductCard
                key={item.id}
                id={item.id}
                url={item.url}
                affiliateUrl={item.affiliate_url}
                merchant={item.merchant}
                title={item.title}
                brand={item.brand}
                price={item.price}
                imageUrl={item.image_url}
                status={item.status}
                onDelete={handleDeleteItem}
              />
            ))}
          </div>
        )}
      </div>

      {/* Footer Logo */}
      <FooterLogo onClearSession={handleClearSession} />

      {/* Input Bar */}
      <InputBar onAddItem={handleAddItem} isAdding={isAdding} />

      {/* Share Dialog */}
      {list && (
        <DialogShare
          open={showShareDialog}
          onClose={() => setShowShareDialog(false)}
          shareUrl={shareUrl}
          pin={list.pin}
        />
      )}
    </div>
  );
};

export default List;
