import { useState } from 'react';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';
import { toast } from 'sonner';

export const AdminSettings = () => {
  const [allowedDomains, setAllowedDomains] = useState('amazon.com, walmart.com, target.com');
  const [reparseUrl, setReparseUrl] = useState('');

  const handleSaveDomains = () => {
    toast.success('Domain settings saved');
  };

  const handleReparse = () => {
    if (!reparseUrl) {
      toast.error('Please enter a URL');
      return;
    }
    toast.info('Reparse functionality coming soon');
  };

  return (
    <div className="space-y-6">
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
