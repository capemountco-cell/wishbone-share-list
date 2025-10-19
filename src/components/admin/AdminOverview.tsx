import { useEffect, useState } from 'react';
import { supabase } from '@/integrations/supabase/client';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';

export const AdminOverview = () => {
  const [stats, setStats] = useState({
    totalWishlists: 0,
    totalItems: 0,
    last24hAdds: 0,
  });

  useEffect(() => {
    fetchStats();
  }, []);

  const fetchStats = async () => {
    try {
      const { count: wishlistsCount } = await supabase
        .from('lists')
        .select('*', { count: 'exact', head: true });

      const { count: itemsCount } = await supabase
        .from('items')
        .select('*', { count: 'exact', head: true });

      const yesterday = new Date();
      yesterday.setHours(yesterday.getHours() - 24);

      const { count: recent } = await supabase
        .from('latest_gifts')
        .select('*', { count: 'exact', head: true })
        .gte('added_at', yesterday.toISOString());

      setStats({
        totalWishlists: wishlistsCount || 0,
        totalItems: itemsCount || 0,
        last24hAdds: recent || 0,
      });
    } catch (error) {
      console.error('Error fetching stats:', error);
    }
  };

  return (
    <div className="grid gap-4 md:grid-cols-3">
      <Card>
        <CardHeader>
          <CardTitle className="text-sm font-medium">Total Wishlists</CardTitle>
        </CardHeader>
        <CardContent>
          <div className="text-2xl font-bold">{stats.totalWishlists}</div>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="text-sm font-medium">Total Items</CardTitle>
        </CardHeader>
        <CardContent>
          <div className="text-2xl font-bold">{stats.totalItems}</div>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="text-sm font-medium">Last 24h Additions</CardTitle>
        </CardHeader>
        <CardContent>
          <div className="text-2xl font-bold">{stats.last24hAdds}</div>
        </CardContent>
      </Card>
    </div>
  );
};
