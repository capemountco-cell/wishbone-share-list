import { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { HeroLogo } from '@/components/HeroLogo';
import { ModalCreateList } from '@/components/ModalCreateList';
import { ModalEnterPin } from '@/components/ModalEnterPin';
import { LatestGiftsFeed } from '@/components/LatestGiftsFeed';
import { Button } from '@/components/ui/button';
import { Plus } from 'lucide-react';
import { supabase } from '@/integrations/supabase/client';
import { toast } from 'sonner';

const Index = () => {
  const navigate = useNavigate();
  const [showCreateModal, setShowCreateModal] = useState(false);
  const [showPinModal, setShowPinModal] = useState(false);
  const [isCreating, setIsCreating] = useState(false);
  const [isLoading, setIsLoading] = useState(false);
  const [showFeed, setShowFeed] = useState(true);

  useEffect(() => {
    checkFeedVisibility();
  }, []);

  const checkFeedVisibility = async () => {
    const { data } = await supabase
      .from('app_config')
      .select('value')
      .eq('key', 'show_latest_gifts_feed')
      .maybeSingle();
    
    if (data) {
      setShowFeed(data.value === 'true');
    }
  };

  const generatePin = (): string => {
    return Math.floor(100000 + Math.random() * 900000).toString();
  };

  const handleCreateList = async (name: string) => {
    setIsCreating(true);
    try {
      const pin = generatePin();
      
      const { data, error } = await supabase
        .from('lists')
        .insert([{ pin, name: name || null }])
        .select()
        .single();

      if (error) throw error;

      // Store PIN in session
      sessionStorage.setItem('wishbone_pin', pin);
      sessionStorage.setItem('wishbone_list_id', data.id);
      
      toast.success('List created successfully!');
      navigate(`/list/${data.id}`);
    } catch (error) {
      console.error('Error creating list:', error);
      toast.error('Failed to create list. Please try again.');
    } finally {
      setIsCreating(false);
      setShowCreateModal(false);
    }
  };

  const handleOpenList = async (pin: string) => {
    setIsLoading(true);
    try {
      const { data, error } = await supabase
        .from('lists')
        .select('*')
        .eq('pin', pin)
        .single();

      if (error || !data) {
        toast.error('Invalid PIN. Please try again.');
        return;
      }

      // Store PIN in session
      sessionStorage.setItem('wishbone_pin', pin);
      sessionStorage.setItem('wishbone_list_id', data.id);
      
      navigate(`/list/${data.id}`);
    } catch (error) {
      console.error('Error opening list:', error);
      toast.error('Failed to open list. Please try again.');
    } finally {
      setIsLoading(false);
      setShowPinModal(false);
    }
  };

  return (
    <div className="min-h-screen flex flex-col items-center pt-3 md:pt-5 pb-4 px-3 bg-background">
      <div className="w-full max-w-2xl space-y-3 text-center">
        {/* Logo */}
        <div className="animate-fade-in">
          <HeroLogo />
        </div>

        {/* Tagline - Two separate lines */}
        <div className="space-y-1 mb-2 animate-fade-in" style={{ animationDelay: '100ms' }}>
          <p className="text-base sm:text-lg text-foreground">
            Create and share wishlists with ease.
          </p>
          <p className="text-base sm:text-lg text-foreground">
            No login required, just a simple PIN.
          </p>
        </div>

        {/* Buttons */}
        <div className="space-y-3 max-w-md mx-auto animate-fade-in" style={{ animationDelay: '200ms' }}>
          <Button
            onClick={() => setShowCreateModal(true)}
            className="w-full bg-primary hover:bg-primary/90 text-primary-foreground h-14 text-base font-semibold"
            style={{ borderRadius: '12px' }}
          >
            <Plus className="w-5 h-5 mr-2" />
            + Create a Wishlist
          </Button>

          <Button
            onClick={() => setShowPinModal(true)}
            variant="outline"
            className="w-full h-14 text-base font-semibold border-2 hover:bg-white transition-all duration-150"
            style={{ 
              borderRadius: '12px',
              borderColor: '#666666',
              color: '#666666'
            }}
            aria-label="Open a wishlist"
          >
            Open a wishlist
          </Button>
        </div>

      </div>

      {/* Latest Gift Ideas Feed */}
      {showFeed && (
        <div className="mt-5 w-full animate-fade-in" style={{ animationDelay: '300ms' }}>
          <LatestGiftsFeed />
        </div>
      )}

      {/* Modals */}
      <ModalCreateList
        open={showCreateModal}
        onClose={() => setShowCreateModal(false)}
        onCreate={handleCreateList}
        isCreating={isCreating}
      />

      <ModalEnterPin
        open={showPinModal}
        onClose={() => setShowPinModal(false)}
        onSubmit={handleOpenList}
        isLoading={isLoading}
      />
    </div>
  );
};

export default Index;
