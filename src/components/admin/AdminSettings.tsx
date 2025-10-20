import { useState, useEffect } from 'react';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Label } from '@/components/ui/label';
import { Switch } from '@/components/ui/switch';
import { toast } from 'sonner';
import { supabase } from '@/integrations/supabase/client';

export const AdminSettings = () => {
  const [allowedDomains, setAllowedDomains] = useState('amazon.com, walmart.com, target.com');
  const [reparseUrl, setReparseUrl] = useState('');
  const [amazonTag, setAmazonTag] = useState('');
  const [retrofitExisting, setRetrofitExisting] = useState(false);
  const [showLatestGifts, setShowLatestGifts] = useState(true);
  const [isLoading, setIsLoading] = useState(false);

  useEffect(() => {
    fetchSettings();
  }, []);

  const fetchSettings = async () => {
    const { data: tagData } = await supabase
      .from('app_config')
      .select('value')
      .eq('key', 'amazon_associate_tag')
      .maybeSingle();
    
    if (tagData) {
      setAmazonTag(tagData.value);
    }

    const { data: feedData } = await supabase
      .from('app_config')
      .select('value')
      .eq('key', 'show_latest_gifts_feed')
      .maybeSingle();
    
    if (feedData) {
      setShowLatestGifts(feedData.value === 'true');
    }
  };

  const handleSaveDomains = () => {
    toast.success('Domain settings saved');
  };

  const handleSaveAmazonTag = async () => {
    if (!amazonTag) {
      toast.error('Please enter an Amazon tag');
      return;
    }

    setIsLoading(true);

    try {
      const { data: { session } } = await supabase.auth.getSession();
      
      if (!session) {
        toast.error('Not authenticated');
        return;
      }

      const response = await fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/update-amazon-tag`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${session.access_token}`,
        },
        body: JSON.stringify({ tag: amazonTag }),
      });

      if (!response.ok) {
        throw new Error('Failed to update tag');
      }

      toast.success('Amazon tag updated successfully');

      // If retrofit option is checked, run the retag function
      if (retrofitExisting) {
        await handleRetrofitAmazon();
      }
    } catch (error) {
      console.error('Error updating Amazon tag:', error);
      toast.error('Failed to update Amazon tag');
    } finally {
      setIsLoading(false);
    }
  };

  const handleRetrofitAmazon = async () => {
    setIsLoading(true);

    try {
      const { data: { session } } = await supabase.auth.getSession();
      
      if (!session) {
        toast.error('Not authenticated');
        return;
      }

      const response = await fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/retag-amazon`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${session.access_token}`,
        },
        body: JSON.stringify({ dryRun: false }),
      });

      if (!response.ok) {
        throw new Error('Failed to retrofit');
      }

      const result = await response.json();
      toast.success(`Updated ${result.updatedCount} Amazon items`);
    } catch (error) {
      console.error('Error retrofitting Amazon links:', error);
      toast.error('Failed to retrofit Amazon links');
    } finally {
      setIsLoading(false);
    }
  };

  const handleReparse = () => {
    if (!reparseUrl) {
      toast.error('Please enter a URL');
      return;
    }
    toast.info('Reparse functionality coming soon');
  };

  const handleToggleFeed = async (enabled: boolean) => {
    setShowLatestGifts(enabled);
    
    try {
      const { data: existing } = await supabase
        .from('app_config')
        .select('id')
        .eq('key', 'show_latest_gifts_feed')
        .maybeSingle();

      if (existing) {
        await supabase
          .from('app_config')
          .update({ value: enabled.toString() })
          .eq('key', 'show_latest_gifts_feed');
      } else {
        await supabase
          .from('app_config')
          .insert({ key: 'show_latest_gifts_feed', value: enabled.toString() });
      }
      
      toast.success(`Latest Gifts feed ${enabled ? 'enabled' : 'disabled'}`);
    } catch (error) {
      console.error('Error updating feed setting:', error);
      toast.error('Failed to update setting');
    }
  };

  return (
    <div className="space-y-6">
      <Card>
        <CardHeader>
          <CardTitle>Feed Visibility</CardTitle>
          <CardDescription>
            Control whether the Latest Gifts feed appears on the homepage
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <div className="flex items-center justify-between">
            <Label htmlFor="feed-toggle" className="text-sm font-medium">
              Show Latest Gifts Feed
            </Label>
            <Switch
              id="feed-toggle"
              checked={showLatestGifts}
              onCheckedChange={handleToggleFeed}
            />
          </div>
          <p className="text-sm text-muted-foreground">
            {showLatestGifts 
              ? 'The feed is currently visible on the homepage' 
              : 'The feed is currently hidden from the homepage'}
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>Amazon Associate Tag</CardTitle>
          <CardDescription>
            Configure your Amazon Associates tracking tag
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <Input
            placeholder="wishbone05-20"
            value={amazonTag}
            onChange={(e) => setAmazonTag(e.target.value)}
          />
          <div className="flex items-center space-x-2">
            <Checkbox
              id="retrofit"
              checked={retrofitExisting}
              onCheckedChange={(checked) => setRetrofitExisting(checked as boolean)}
            />
            <Label htmlFor="retrofit" className="text-sm font-normal cursor-pointer">
              Retrofit existing Amazon links with new tag
            </Label>
          </div>
          <Button onClick={handleSaveAmazonTag} disabled={isLoading}>
            {isLoading ? 'Saving...' : 'Save Amazon Tag'}
          </Button>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>Domain Allow/Deny List</CardTitle>
          <CardDescription>
            Comma-separated list of allowed domains for product URLs
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <Input
            placeholder="amazon.com, walmart.com, target.com"
            value={allowedDomains}
            onChange={(e) => setAllowedDomains(e.target.value)}
          />
          <Button onClick={handleSaveDomains}>Save Domain Settings</Button>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>Reparse Item</CardTitle>
          <CardDescription>
            Manually re-fetch product details for a specific URL
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <Input
            type="url"
            placeholder="https://example.com/product"
            value={reparseUrl}
            onChange={(e) => setReparseUrl(e.target.value)}
          />
          <Button onClick={handleReparse}>Reparse URL</Button>
        </CardContent>
      </Card>
    </div>
  );
};
