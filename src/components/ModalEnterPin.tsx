import { useState } from 'react';
import { Dialog, DialogContent } from '@/components/ui/dialog';
import { Button } from '@/components/ui/button';
import { InputOTP, InputOTPGroup, InputOTPSlot } from '@/components/ui/input-otp';
import { X, LogIn } from 'lucide-react';

interface ModalEnterPinProps {
  open: boolean;
  onClose: () => void;
  onSubmit: (pin: string) => void;
  isLoading?: boolean;
}

export const ModalEnterPin = ({ open, onClose, onSubmit, isLoading }: ModalEnterPinProps) => {
  const [pin, setPin] = useState('');

  const handleSubmit = () => {
    if (pin.length === 6) {
      onSubmit(pin);
      setPin('');
    }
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
        
        <div className="space-y-4">
          <h2 className="text-xl sm:text-2xl font-bold text-foreground">Enter Your PIN</h2>
          <p className="text-sm text-muted-foreground">
            Enter your 6-digit PIN to access your wishlist
          </p>
          
          <div className="flex justify-center py-4">
            <InputOTP
              maxLength={6}
              value={pin}
              onChange={(value) => setPin(value)}
              onComplete={handleSubmit}
            >
              <InputOTPGroup>
                <InputOTPSlot index={0} className="w-10 h-12 sm:w-12 sm:h-14 text-lg border-primary/40" />
                <InputOTPSlot index={1} className="w-10 h-12 sm:w-12 sm:h-14 text-lg border-primary/40" />
                <InputOTPSlot index={2} className="w-10 h-12 sm:w-12 sm:h-14 text-lg border-primary/40" />
                <InputOTPSlot index={3} className="w-10 h-12 sm:w-12 sm:h-14 text-lg border-primary/40" />
                <InputOTPSlot index={4} className="w-10 h-12 sm:w-12 sm:h-14 text-lg border-primary/40" />
                <InputOTPSlot index={5} className="w-10 h-12 sm:w-12 sm:h-14 text-lg border-primary/40" />
              </InputOTPGroup>
            </InputOTP>
          </div>

          <div className="flex gap-3">
            <Button
              onClick={onClose}
              variant="outline"
              className="flex-1 h-12"
              style={{ borderRadius: '12px' }}
              disabled={isLoading}
            >
              Back
            </Button>
            <Button
              onClick={handleSubmit}
              disabled={pin.length !== 6 || isLoading}
              className="flex-1 bg-primary hover:bg-primary/90 text-primary-foreground h-12 font-semibold"
              style={{ borderRadius: '12px' }}
              aria-label="Submit PIN"
            >
              <LogIn className="w-4 h-4 mr-2" />
              {isLoading ? 'Loading...' : 'Submit'}
            </Button>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
};
