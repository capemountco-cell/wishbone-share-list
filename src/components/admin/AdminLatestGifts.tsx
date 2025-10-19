import { useEffect, useState } from 'react';
import { supabase } from '@/integrations/supabase/client';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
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
    try {
      const { error } = await supabase
        .from('latest_gifts')
        .delete()
        .eq('id', id);

      if (error) throw error;
      
      setGifts(gifts.filter(g => g.id !== id));
      toast.success('Gift removed');
    } catch (error) {
      console.error('Error deleting gift:', error);
      toast.error('Failed to remove gift');
    }
  };

  return (
    <Card>
      <CardHeader>
        <CardTitle>Latest Gifts Feed</CardTitle>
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
  );
};
