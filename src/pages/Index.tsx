import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { HeroLogo } from '@/components/HeroLogo';
import { ModalCreateList } from '@/components/ModalCreateList';
import { ModalEnterPin } from '@/components/ModalEnterPin';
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
    <div className="min-h-screen flex flex-col items-center justify-center p-4 bg-background">
      <div className="w-full max-w-2xl space-y-8 text-center">
        {/* Logo */}
        <HeroLogo />

        {/* Tagline */}
        <p className="text-base sm:text-lg text-foreground max-w-md mx-auto">
          Create and share wishlists with ease. No login required, just a simple PIN.
        </p>

        {/* Buttons */}
        <div className="space-y-4 max-w-md mx-auto">
          <Button
            onClick={() => setShowCreateModal(true)}
            className="w-full bg-primary hover:bg-primary/90 text-primary-foreground rounded-xl h-14 text-base font-semibold"
          >
            <Plus className="w-5 h-5 mr-2" />
            Create A New Wishlist
          </Button>

          <Button
            onClick={() => setShowPinModal(true)}
            variant="outline"
            className="w-full rounded-xl h-14 text-base font-semibold border-2"
          >
            Open My Wishlist
          </Button>
        </div>

        {/* Latest Gift Ideas placeholder - can be expanded later */}
        <div className="pt-12">
          <h2 className="text-2xl font-bold text-foreground mb-4">Latest Gift Ideas</h2>
          <p className="text-sm text-muted-foreground">Create your first wishlist to get started!</p>
        </div>
      </div>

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
