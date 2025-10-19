import { useState } from 'react';
import { Dialog, DialogContent } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';
import { X } from 'lucide-react';

interface ModalCreateListProps {
  open: boolean;
  onClose: () => void;
  onCreate: (name: string) => void;
  isCreating?: boolean;
}

export const ModalCreateList = ({ open, onClose, onCreate, isCreating }: ModalCreateListProps) => {
  const [name, setName] = useState('');

  const handleCreate = () => {
    onCreate(name.trim());
    setName('');
  };

  return (
    <Dialog open={open} onOpenChange={onClose}>
      <DialogContent className="sm:max-w-md bg-card rounded-xl p-4 sm:p-5" showCloseButton={false}>
        <button
          id="ModalClose"
          onClick={onClose}
          className="absolute top-3 right-3 w-8 h-8 flex items-center justify-center text-foreground/70 hover:text-foreground transition-colors"
          aria-label="Close dialog"
        >
          <X className="w-5 h-5" />
        </button>
        
        <div className="space-y-3">
          <h2 className="text-xl sm:text-2xl font-bold text-foreground">Create New List</h2>
          <p className="text-sm text-muted-foreground">
            Give your wishlist a name (optional)
          </p>
          
          <div className="space-y-2">
            <label htmlFor="list-name" className="text-sm font-medium text-foreground">
              List Name
            </label>
            <Input
              id="list-name"
              placeholder="My Wishlist"
              value={name}
              onChange={(e) => setName(e.target.value)}
              onKeyDown={(e) => e.key === 'Enter' && !isCreating && handleCreate()}
              className="rounded-xl border-2 border-primary/40 focus:border-primary"
            />
          </div>

          <Button
            onClick={handleCreate}
            disabled={isCreating}
            className="w-full bg-primary hover:bg-primary/90 text-primary-foreground rounded-xl h-12 text-base font-semibold"
          >
            {isCreating ? 'Creating...' : 'Create'}
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
};
