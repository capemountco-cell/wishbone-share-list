import { useEffect, useState } from 'react';
import { supabase } from '@/integrations/supabase/client';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { BarChart, Bar, XAxis, YAxis, CartesianGrid, Tooltip, Legend, ResponsiveContainer } from 'recharts';
import { Button } from '@/components/ui/button';
import { Textarea } from '@/components/ui/textarea';
import { toast } from 'sonner';
import { MessageSquare } from 'lucide-react';

type TimeRange = 'today' | 'yesterday' | '7days' | '30days' | 'all';

interface ChartData {
  date: string;
  wishlists: number;
  shares: number;
}

export const AdminAnalytics = () => {
  const [timeRange, setTimeRange] = useState<TimeRange>('7days');
  const [chartData, setChartData] = useState<ChartData[]>([]);
  const [aiQuery, setAiQuery] = useState('');
  const [aiResponse, setAiResponse] = useState('');
  const [isAiLoading, setIsAiLoading] = useState(false);
  const [stats, setStats] = useState({
    wishlists: 0,
    shares: 0,
  });

  useEffect(() => {
    fetchAnalytics();
  }, [timeRange]);

  const getDateFilter = () => {
    const now = new Date();
    switch (timeRange) {
      case 'today':
        const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        return today.toISOString();
      case 'yesterday':
        const yesterday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
        return yesterday.toISOString();
      case '7days':
        const week = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);
        return week.toISOString();
      case '30days':
        const month = new Date(now.getTime() - 30 * 24 * 60 * 60 * 1000);
        return month.toISOString();
      default:
        return null;
    }
  };

  const fetchAnalytics = async () => {
    try {
      const dateFilter = getDateFilter();
      
      // Fetch wishlists count
      let wishlistsQuery = supabase
        .from('lists')
        .select('*', { count: 'exact', head: true });
      
      if (dateFilter) {
        wishlistsQuery = wishlistsQuery.gte('created_at', dateFilter);
      }

      const { count: wishlistsCount } = await wishlistsQuery;

      // Fetch shares count
      let sharesQuery = supabase
        .from('shares')
        .select('*', { count: 'exact', head: true });
      
      if (dateFilter) {
        sharesQuery = sharesQuery.gte('shared_at', dateFilter);
      }

      const { count: sharesCount } = await sharesQuery;

      setStats({
        wishlists: wishlistsCount || 0,
        shares: sharesCount || 0,
      });

      // Fetch data for chart
      let wishlistsDataQuery = supabase
        .from('lists')
        .select('created_at');
      
      let sharesDataQuery = supabase
        .from('shares')
        .select('shared_at');

      if (dateFilter) {
        wishlistsDataQuery = wishlistsDataQuery.gte('created_at', dateFilter);
        sharesDataQuery = sharesDataQuery.gte('shared_at', dateFilter);
      }

      const [{ data: wishlistsData }, { data: sharesData }] = await Promise.all([
        wishlistsDataQuery,
        sharesDataQuery,
      ]);

      // Group by date
      const dateMap = new Map<string, { wishlists: number; shares: number }>();

      wishlistsData?.forEach(item => {
        const date = new Date(item.created_at).toLocaleDateString();
        const current = dateMap.get(date) || { wishlists: 0, shares: 0 };
        dateMap.set(date, { ...current, wishlists: current.wishlists + 1 });
      });

      sharesData?.forEach(item => {
        const date = new Date(item.shared_at).toLocaleDateString();
        const current = dateMap.get(date) || { wishlists: 0, shares: 0 };
        dateMap.set(date, { ...current, shares: current.shares + 1 });
      });

      const chartData = Array.from(dateMap.entries())
        .map(([date, counts]) => ({
          date,
          ...counts,
        }))
        .sort((a, b) => new Date(a.date).getTime() - new Date(b.date).getTime());

      setChartData(chartData);
    } catch (error) {
      console.error('Error fetching analytics:', error);
      toast.error('Failed to fetch analytics');
    }
  };

  const handleAiQuery = async () => {
    if (!aiQuery.trim()) {
      toast.error('Please enter a question');
      return;
    }

    setIsAiLoading(true);
    try {
      const { data: { session } } = await supabase.auth.getSession();
      
      if (!session) {
        toast.error('Not authenticated');
        return;
      }

      // Prepare data context for AI
      const context = {
        timeRange,
        stats,
        chartData,
        totalWishlists: stats.wishlists,
        totalShares: stats.shares,
      };

      const response = await fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/ai-analytics`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${session.access_token}`,
        },
        body: JSON.stringify({ 
          query: aiQuery,
          context,
        }),
      });

      if (!response.ok) {
        throw new Error('AI query failed');
      }

      const result = await response.json();
      setAiResponse(result.response);
    } catch (error) {
      console.error('Error querying AI:', error);
      toast.error('Failed to get AI response');
    } finally {
      setIsAiLoading(false);
    }
  };

  return (
    <div className="space-y-6">
      <Card>
        <CardHeader>
          <div className="flex items-center justify-between">
            <div>
              <CardTitle>Analytics Dashboard</CardTitle>
              <CardDescription>View wishlists and shares data</CardDescription>
            </div>
            <Select value={timeRange} onValueChange={(value) => setTimeRange(value as TimeRange)}>
              <SelectTrigger className="w-[180px]">
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                <SelectItem value="today">Today</SelectItem>
                <SelectItem value="yesterday">Yesterday</SelectItem>
                <SelectItem value="7days">Last 7 Days</SelectItem>
                <SelectItem value="30days">Last 30 Days</SelectItem>
                <SelectItem value="all">All Time</SelectItem>
              </SelectContent>
            </Select>
          </div>
        </CardHeader>
        <CardContent>
          <div className="grid gap-4 md:grid-cols-2 mb-8">
            <Card>
              <CardHeader className="pb-2">
                <CardTitle className="text-sm font-medium">Wishlists Created</CardTitle>
              </CardHeader>
              <CardContent>
                <div className="text-3xl font-bold">{stats.wishlists}</div>
              </CardContent>
            </Card>
            <Card>
              <CardHeader className="pb-2">
                <CardTitle className="text-sm font-medium">Shares</CardTitle>
              </CardHeader>
              <CardContent>
                <div className="text-3xl font-bold">{stats.shares}</div>
              </CardContent>
            </Card>
          </div>

          {chartData.length > 0 && (
            <ResponsiveContainer width="100%" height={300}>
              <BarChart data={chartData}>
                <CartesianGrid strokeDasharray="3 3" />
                <XAxis dataKey="date" />
                <YAxis />
                <Tooltip />
                <Legend />
                <Bar dataKey="wishlists" fill="hsl(var(--primary))" name="Wishlists" />
                <Bar dataKey="shares" fill="hsl(var(--accent))" name="Shares" />
              </BarChart>
            </ResponsiveContainer>
          )}
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2">
            <MessageSquare className="w-5 h-5" />
            AI Data Assistant
          </CardTitle>
          <CardDescription>Ask questions about your analytics data</CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <Textarea
            placeholder="Ask a question about your data, e.g., 'What are the trends in wishlists?'"
            value={aiQuery}
            onChange={(e) => setAiQuery(e.target.value)}
            rows={3}
          />
          <Button onClick={handleAiQuery} disabled={isAiLoading}>
            {isAiLoading ? 'Thinking...' : 'Ask AI'}
          </Button>
          {aiResponse && (
            <div className="mt-4 p-4 bg-muted rounded-lg">
              <p className="text-sm whitespace-pre-wrap">{aiResponse}</p>
            </div>
          )}
        </CardContent>
      </Card>
    </div>
  );
};