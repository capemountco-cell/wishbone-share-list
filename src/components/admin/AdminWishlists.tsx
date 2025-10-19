import { useEffect, useState } from 'react';
import { supabase } from '@/integrations/supabase/client';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';

interface Wishlist {
  id: string;
  name: string;
  pin: string;
  created_at: string;
  updated_at: string;
}

export const AdminWishlists = () => {
  const [wishlists, setWishlists] = useState<Wishlist[]>([]);
  const [search, setSearch] = useState('');

  useEffect(() => {
    fetchWishlists();
  }, []);

  const fetchWishlists = async () => {
    try {
      const { data, error } = await supabase
        .from('lists')
        .select('*')
        .order('created_at', { ascending: false });

      if (error) throw error;
      setWishlists(data || []);
    } catch (error) {
      console.error('Error fetching wishlists:', error);
    }
  };

  const filteredWishlists = wishlists.filter(
    (list) =>
      list.name?.toLowerCase().includes(search.toLowerCase()) ||
      list.pin.includes(search)
  );

  return (
    <Card>
      <CardHeader>
        <CardTitle>Wishlists</CardTitle>
        <Input
          placeholder="Search by name or PIN..."
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          className="mt-4"
        />
      </CardHeader>
      <CardContent>
        <Table>
          <TableHeader>
            <TableRow>
              <TableHead>Name</TableHead>
              <TableHead>PIN</TableHead>
              <TableHead>Created</TableHead>
              <TableHead>Last Updated</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {filteredWishlists.map((list) => (
              <TableRow key={list.id}>
                <TableCell className="font-medium">{list.name || 'Untitled'}</TableCell>
                <TableCell>{list.pin}</TableCell>
                <TableCell>{new Date(list.created_at).toLocaleDateString()}</TableCell>
                <TableCell>{new Date(list.updated_at).toLocaleDateString()}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </CardContent>
    </Card>
  );
};
