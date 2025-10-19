import { useState } from 'react';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';

interface InputBarProps {
  onAddItem: (url: string) => void;
  isAdding?: boolean;
}

export const InputBar = ({ onAddItem, isAdding }: InputBarProps) => {
  const [url, setUrl] = useState('');

  const handlePaste = () => {
    if (url.trim() && !isAdding) {
      onAddItem(url.trim());
      setUrl('');
    }
  };

  return (
    <div 
      className="fixed bottom-0 left-0 right-0 z-40"
      style={{ paddingBottom: 'env(safe-area-inset-bottom)' }}
    >
      <div className="max-w-[680px] mx-auto px-4 pb-4">
        <div className="bg-background rounded-xl shadow-lg border border-border p-3 flex gap-2">
          <Input
            type="url"
            placeholder="Paste a link from any site"
            value={url}
            onChange={(e) => setUrl(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && !isAdding && handlePaste()}
            disabled={isAdding}
            className="flex-1 border-none bg-transparent focus-visible:ring-1 focus-visible:ring-primary rounded-xl"
          />
          <Button
            onClick={handlePaste}
            disabled={!url.trim() || isAdding}
            className="bg-primary hover:bg-primary/90 text-primary-foreground rounded-xl px-6 font-semibold"
          >
            {isAdding ? 'Adding...' : 'Paste'}
          </Button>
        </div>
      </div>
    </div>
  );
};
