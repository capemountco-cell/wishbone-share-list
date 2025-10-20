import { useEffect, useState } from 'react';
import { supabase } from '@/integrations/supabase/client';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from '@/components/ui/alert-dialog';
import { ExternalLink, Trash2 } from 'lucide-react';
import { toast } from 'sonner';

interface LatestGift {
  id: string;
  title: string;
  price: number;
  merchant: string;
  product_url: string;
  has_image: boolean;
  added_at: string;
}

export const AdminLatestGifts = () => {
  const [gifts, setGifts] = useState<LatestGift[]>([]);
  const [showClearDialog, setShowClearDialog] = useState(false);
  const [clearConfirmation, setClearConfirmation] = useState('');
  const [isDeleting, setIsDeleting] = useState(false);

  useEffect(() => {
    fetchGifts();
  }, []);

  const fetchGifts = async () => {
    try {
      const { data, error } = await supabase
        .from('latest_gifts')
        .select('*')
        .order('added_at', { ascending: false })
        .limit(50);

      if (error) throw error;
      setGifts(data || []);
    } catch (error) {
      console.error('Error fetching gifts:', error);
    }
  };

  const handleDelete = async (id: string) => {
    setIsDeleting(true);

    try {
      const { data: { session } } = await supabase.auth.getSession();
      
      if (!session) {
        toast.error('Not authenticated');
        return;
      }

      const response = await fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/delete-latest-gift`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${session.access_token}`,
        },
        body: JSON.stringify({ id }),
      });

      if (!response.ok) {
        throw new Error('Failed to delete');
      }

      setGifts(prev => prev.filter(g => g.id !== id));
      toast.success('Gift deleted', { duration: 1200 });
    } catch (error) {
      console.error('Error deleting gift:', error);
      toast.error('Failed to delete gift', { duration: 1200 });
    } finally {
      setIsDeleting(false);
    }
  };

  const handleClearAll = async () => {
    if (clearConfirmation !== 'DELETE ALL') {
      toast.error('Please type "DELETE ALL" to confirm', { duration: 1200 });
      return;
    }

    setIsDeleting(true);

    try {
      const { data: { session } } = await supabase.auth.getSession();
      
      if (!session) {
        toast.error('Not authenticated', { duration: 1200 });
        return;
      }

      const response = await fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/delete-latest-gift`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${session.access_token}`,
        },
        body: JSON.stringify({ clearAll: true, confirmation: clearConfirmation }),
      });

      if (!response.ok) {
        throw new Error('Failed to clear all');
      }

      setGifts([]);
      toast.success('All gifts cleared', { duration: 1200 });
      setShowClearDialog(false);
      setClearConfirmation('');
    } catch (error) {
      console.error('Error clearing gifts:', error);
      toast.error('Failed to clear all gifts', { duration: 1200 });
    } finally {
      setIsDeleting(false);
    }
  };

  return (
    <>
      <Card>
        <CardHeader className="flex flex-row items-center justify-between">
          <CardTitle>Latest Gifts ({gifts.length})</CardTitle>
          <div className="flex gap-2">
            <Button
              variant="outline"
              onClick={fetchGifts}
            >
              Reload Feed
            </Button>
            <Button
              variant="destructive"
              onClick={() => setShowClearDialog(true)}
              disabled={gifts.length === 0}
            >
              Delete ALL
            </Button>
          </div>
        </CardHeader>
      <CardContent>
        <Table>
          <TableHeader>
            <TableRow>
              <TableHead>Title</TableHead>
              <TableHead>Price</TableHead>
              <TableHead>Merchant</TableHead>
              <TableHead>Image</TableHead>
              <TableHead>Added</TableHead>
              <TableHead>Actions</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {gifts.map((gift) => (
              <TableRow key={gift.id}>
                <TableCell className="font-medium max-w-xs truncate">
                  {gift.title || 'No title'}
                </TableCell>
                <TableCell>${gift.price?.toFixed(2) || '0.00'}</TableCell>
                <TableCell>{gift.merchant || 'Unknown'}</TableCell>
                <TableCell>{gift.has_image ? '✓' : '✗'}</TableCell>
                <TableCell>{new Date(gift.added_at).toLocaleDateString()}</TableCell>
                <TableCell>
                  <div className="flex gap-2">
                    <Button
                      size="sm"
                      variant="outline"
                      onClick={() => window.open(gift.product_url, '_blank')}
                    >
                      <ExternalLink className="h-4 w-4" />
                    </Button>
                    <Button
                      size="sm"
                      variant="destructive"
                      onClick={() => handleDelete(gift.id)}
                      disabled={isDeleting}
                    >
                      <Trash2 className="h-4 w-4" />
                    </Button>
                  </div>
                </TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </CardContent>
    </Card>

    <AlertDialog open={showClearDialog} onOpenChange={setShowClearDialog}>
      <AlertDialogContent>
        <AlertDialogHeader>
          <AlertDialogTitle>Clear All Latest Gifts?</AlertDialogTitle>
          <AlertDialogDescription>
            This will permanently delete all {gifts.length} gift ideas from the Latest Gifts feed.
            This action cannot be undone.
          </AlertDialogDescription>
        </AlertDialogHeader>
        <div className="py-4">
          <label className="text-sm font-medium">
            Type "DELETE ALL" to confirm:
          </label>
          <Input
            value={clearConfirmation}
            onChange={(e) => setClearConfirmation(e.target.value)}
            placeholder="DELETE ALL"
            className="mt-2"
          />
        </div>
        <AlertDialogFooter>
          <AlertDialogCancel onClick={() => {
            setShowClearDialog(false);
            setClearConfirmation('');
          }}>
            Cancel
          </AlertDialogCancel>
          <AlertDialogAction
            onClick={handleClearAll}
            disabled={clearConfirmation !== 'DELETE ALL' || isDeleting}
            className="bg-destructive text-destructive-foreground hover:bg-destructive/90"
          >
            {isDeleting ? 'Deleting...' : 'Delete All'}
          </AlertDialogAction>
        </AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  </>
  );
};
