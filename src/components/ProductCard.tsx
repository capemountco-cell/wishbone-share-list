import { ExternalLink, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/button';

interface ProductCardProps {
  id: string;
  url: string;
  affiliateUrl?: string;
  merchant?: string;
  title?: string;
  brand?: string;
  price?: number;
  imageUrl?: string;
  status?: 'full' | 'partial';
  onDelete: (id: string) => void;
}

export const ProductCard = ({
  id,
  url,
  affiliateUrl,
  merchant,
  title = 'Untitled Product',
  brand = 'Unknown',
  price,
  imageUrl,
  status = 'full',
  onDelete,
}: ProductCardProps) => {
  const openProductUrl = () => {
    // Use affiliate URL if available (for Amazon), otherwise use regular URL
    const urlToOpen = affiliateUrl || url;
    if (urlToOpen) window.open(urlToOpen, '_blank');
  };

  // Clean brand name - remove "from " and title case
  const cleanBrand = brand
    .replace(/^from\s+/i, '')
    .split(' ')
    .map(word => word.charAt(0).toUpperCase() + word.slice(1).toLowerCase())
    .join(' ');

  const formattedPrice = price ? `$${price.toFixed(2)}` : null;

  return (
    <div className="bg-card rounded-md shadow-sm overflow-hidden border border-border transition-all active:bg-secondary animate-fade-in">
      {/* Delete Button */}
      <div className="relative">
        <Button
          onClick={() => onDelete(id)}
          variant="destructive"
          size="icon"
          className="absolute top-2 right-2 rounded-xl z-10"
        >
          <Trash2 className="w-4 h-4" />
        </Button>
        
        {/* Image */}
        <div 
          onClick={openProductUrl}
          className="cursor-pointer aspect-[4/5] bg-input flex items-center justify-center overflow-hidden rounded-t-md"
        >
          {imageUrl ? (
            <img 
              src={imageUrl} 
              alt={title} 
              className="w-full h-full object-cover"
            />
          ) : (
            <div className="text-muted-foreground text-sm">No image</div>
          )}
        </div>
      </div>

      {/* Content */}
      <div className="p-2.5 space-y-1">
        {/* Brand - clickable */}
        <div 
          onClick={openProductUrl}
          className="text-sm text-muted-foreground cursor-pointer hover:text-foreground transition-colors"
        >
          {cleanBrand}
        </div>

        {/* Title - clickable */}
        <h3 
          onClick={openProductUrl}
          className="font-medium text-foreground line-clamp-2 cursor-pointer hover:text-primary transition-colors"
        >
          {title}
          {status === 'partial' && (
            <span className="ml-2 text-xs text-muted-foreground">Loading details...</span>
          )}
        </h3>

        {/* Price and Link */}
        <div className="flex items-center justify-between pt-2">
          {formattedPrice && (
            <div 
              onClick={openProductUrl}
              className="text-lg font-bold text-foreground cursor-pointer hover:text-primary transition-colors"
            >
              {formattedPrice}
            </div>
          )}
          <Button
            onClick={openProductUrl}
            variant="ghost"
            size="icon"
            className="ml-auto"
            disabled={!url}
          >
            <ExternalLink className="w-4 h-4" />
          </Button>
        </div>
      </div>
    </div>
  );
};
