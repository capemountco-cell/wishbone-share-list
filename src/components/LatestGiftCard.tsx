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
      className="bg-card shadow-sm overflow-hidden transition-all hover:shadow-md rounded-md border border-border flex flex-col h-[280px] animate-fade-in"
    >
      <div 
        onClick={openProductUrl}
        className="cursor-pointer bg-muted flex items-center justify-center overflow-hidden h-[60%] flex-shrink-0 rounded-t-md"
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
      
      <div className="p-2.5 flex flex-col justify-between h-[40%]">
        <div className="flex-1">
          <h3 
            onClick={openProductUrl}
            className="font-bold text-sm mb-1 cursor-pointer hover:text-primary transition-colors line-clamp-2"
          >
            {title || 'Untitled Product'}
          </h3>
          
          <div className="flex items-center justify-between">
            {formattedPrice && (
              <p className="text-base font-semibold text-foreground">
                {formattedPrice}
              </p>
            )}
            <button
              onClick={openProductUrl}
              className="p-1 hover:bg-muted rounded transition-colors"
              aria-label="Open product link"
            >
              <ExternalLink size={16} className="text-muted-foreground" />
            </button>
          </div>
        </div>
        
        {merchant && (
          <p className="text-xs text-muted-foreground capitalize mt-1">
            {merchant}
          </p>
        )}
      </div>
    </div>
  );
};
