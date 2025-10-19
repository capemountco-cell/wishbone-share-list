import { ExternalLink } from 'lucide-react';

interface LatestGiftCardProps {
  id: string;
  title?: string;
  price?: number;
  imageUrl?: string;
  merchant?: string;
  productUrl: string;
  affiliateUrl?: string;
  hasImage: boolean;
}

export const LatestGiftCard = ({
  title,
  price,
  imageUrl,
  merchant,
  productUrl,
  affiliateUrl,
  hasImage,
}: LatestGiftCardProps) => {
  const openProductUrl = () => {
    // Use affiliate URL for Amazon, otherwise use product URL
    const urlToOpen = affiliateUrl || productUrl;
    window.open(urlToOpen, '_blank', 'noopener,noreferrer');
  };

  const formattedPrice = price 
    ? new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' }).format(price)
    : null;

  return (
    <div 
      className="bg-card rounded-2xl shadow-sm overflow-hidden transition-all hover:shadow-md"
      style={{
        border: '1px solid hsl(var(--border))',
      }}
    >
      <div 
        onClick={openProductUrl}
        className="cursor-pointer aspect-square bg-muted flex items-center justify-center overflow-hidden"
      >
        {hasImage && imageUrl ? (
          <img 
            src={imageUrl} 
            alt={title || 'Product'} 
            className="w-full h-full object-cover"
          />
        ) : (
          <div className="text-muted-foreground text-sm">
            No image
          </div>
        )}
      </div>
      
      <div className="p-4">
        <h3 
          onClick={openProductUrl}
          className="font-semibold text-base mb-1 cursor-pointer hover:text-primary transition-colors line-clamp-2"
        >
          {title || 'Untitled Product'}
        </h3>
        
        {formattedPrice && (
          <div className="flex items-center justify-between mb-2">
            <p className="text-xl font-bold text-foreground">
              {formattedPrice}
            </p>
            <button
              onClick={openProductUrl}
              className="p-2 hover:bg-muted rounded-lg transition-colors"
              aria-label="Open product link"
            >
              <ExternalLink size={18} className="text-muted-foreground" />
            </button>
          </div>
        )}
        
        {merchant && (
          <p className="text-sm text-muted-foreground">
            {merchant}
          </p>
        )}
      </div>
    </div>
  );
};
