import { Share2 } from 'lucide-react';
import { Button } from '@/components/ui/button';

interface ListHeaderProps {
  pin: string;
  onShare: () => void;
}

export const ListHeader = ({ pin, onShare }: ListHeaderProps) => {
  return (
    <header className="grid grid-cols-[1fr_auto] items-center gap-4 px-4 py-3">
      {/* PIN Badge */}
      <div className="text-left">
        <span className="text-muted-foreground text-sm sm:text-base font-normal">PIN: </span>
        <span className="text-foreground text-sm sm:text-base font-bold">{pin || '------'}</span>
      </div>

      {/* Share Button */}
      <Button
        onClick={onShare}
        variant="ghost"
        className="flex items-center gap-2 text-sm sm:text-base font-medium"
      >
        <Share2 className="w-4 h-4" />
        Share
      </Button>
    </header>
  );
};
