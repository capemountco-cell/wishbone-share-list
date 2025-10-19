import { Dialog, DialogContent } from '@/components/ui/dialog';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { X, Copy } from 'lucide-react';
import { QRCodeSVG } from 'qrcode.react';
import { toast } from 'sonner';

interface DialogShareProps {
  open: boolean;
  onClose: () => void;
  shareUrl: string;
  pin: string;
}

export const DialogShare = ({ open, onClose, shareUrl, pin }: DialogShareProps) => {
  const copyToClipboard = (text: string, label: string) => {
    navigator.clipboard.writeText(text);
    toast.success(`${label} copied to clipboard`);
  };

  return (
    <Dialog open={open} onOpenChange={onClose}>
      <DialogContent className="sm:max-w-md bg-card rounded-3xl p-6 shadow-xl" showCloseButton={false}>
        <button
          id="ModalClose"
          onClick={onClose}
          className="absolute top-3 right-3 w-8 h-8 flex items-center justify-center text-foreground/70 hover:text-foreground transition-colors"
          aria-label="Close dialog"
        >
          <X className="w-5 h-5" />
        </button>
        
        <div className="space-y-5">
          <div>
            <h2 className="text-2xl font-bold text-foreground">Share Your Wishlist</h2>
            <p className="text-sm text-muted-foreground mt-1">
              Anyone with this link can view your wishlist
            </p>
          </div>

          {/* QR Code */}
          <div className="flex justify-center p-6 bg-background rounded-2xl">
            <QRCodeSVG 
              value={shareUrl} 
              size={200}
              fgColor="#0F0F0F"
              level="H"
            />
          </div>

          {/* Share URL */}
          <div className="space-y-2">
            <div className="flex gap-2">
              <Input
                value={shareUrl}
                readOnly
                className="rounded-xl border-2 border-primary/40 bg-input"
              />
              <Button
                onClick={() => copyToClipboard(shareUrl, 'Link')}
                variant="outline"
                size="icon"
                className="shrink-0 rounded-xl border-primary/40"
              >
                <Copy className="w-4 h-4" />
              </Button>
            </div>
          </div>

          {/* PIN */}
          <div className="space-y-2">
            <label className="text-sm font-medium text-foreground">PIN</label>
            <div className="flex gap-2">
              <Input
                value={pin}
                readOnly
                className="rounded-xl border-2 border-primary/40 bg-input text-center text-xl font-bold tracking-wider"
              />
              <Button
                onClick={() => copyToClipboard(pin, 'PIN')}
                variant="outline"
                className="shrink-0 rounded-xl border-primary/40 px-4"
              >
                <Copy className="w-4 h-4 mr-2" />
                Copy PIN
              </Button>
            </div>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
};
