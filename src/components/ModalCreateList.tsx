import { useState, useRef } from 'react';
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
  const [isFocused, setIsFocused] = useState(false);
  const inputRef = useRef<HTMLInputElement>(null);

  const handleCreate = () => {
    onCreate(name.trim());
    setName('');
  };

  return (
    <Dialog open={open} onOpenChange={onClose}>
      <DialogContent className="sm:max-w-md bg-card p-4 sm:p-5" style={{ borderRadius: '12px' }} showCloseButton={false}>
        <button
          id="ModalClose"
          onClick={onClose}
          className="absolute top-3 right-3 w-8 h-8 flex items-center justify-center text-foreground/70 hover:text-foreground transition-colors"
          aria-label="Close dialog"
        >
          <X className="w-5 h-5" />
        </button>
        
        <div className="space-y-3">
          <h2 className="text-xl sm:text-2xl font-bold text-foreground">Create A Wishlist</h2>
          <p className="text-sm text-muted-foreground">
            Give your wishlist a name (optional)
          </p>
          
          <div className="space-y-2">
            <label htmlFor="list-name" className="text-sm font-medium text-foreground">
              List Name
            </label>
            <div 
              className={`rounded-xl cursor-text transition-all ${
                isFocused 
                  ? 'border-primary shadow-[0_0_0_4px_rgba(71,3,20,0.12)]' 
                  : 'border-[#D7D7D7]'
              }`}
              style={{ border: '1px solid', borderRadius: '12px' }}
              onClick={() => inputRef.current?.focus()}
            >
              <Input
                ref={inputRef}
                id="list-name"
                placeholder="My Wishlist"
                value={name}
                onChange={(e) => setName(e.target.value)}
                onKeyDown={(e) => e.key === 'Enter' && !isCreating && handleCreate()}
                onFocus={() => setIsFocused(true)}
                onBlur={() => setIsFocused(false)}
                className="border-0 outline-none shadow-none bg-transparent"
                style={{ border: 'none', outline: 'none', boxShadow: 'none' }}
              />
            </div>
          </div>

          <Button
            onClick={handleCreate}
            disabled={isCreating}
            className="w-full bg-primary hover:bg-primary/90 text-primary-foreground h-12 text-base font-semibold"
            style={{ borderRadius: '12px' }}
          >
            {isCreating ? 'Creating...' : 'Create'}
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
};
