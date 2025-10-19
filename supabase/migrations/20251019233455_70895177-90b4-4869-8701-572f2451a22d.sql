-- Add affiliate URL tracking fields to items table
ALTER TABLE public.items
ADD COLUMN IF NOT EXISTS original_url TEXT,
ADD COLUMN IF NOT EXISTS canonical_url TEXT,
ADD COLUMN IF NOT EXISTS affiliate_url TEXT,
ADD COLUMN IF NOT EXISTS merchant TEXT;

-- Add affiliate URL tracking fields to latest_gifts table
ALTER TABLE public.latest_gifts
ADD COLUMN IF NOT EXISTS affiliate_url TEXT;

-- Create config table for storing app settings
CREATE TABLE IF NOT EXISTS public.app_config (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  key TEXT UNIQUE NOT NULL,
  value TEXT NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);

-- Enable RLS on app_config
ALTER TABLE public.app_config ENABLE ROW LEVEL SECURITY;

-- Only admins can manage config
CREATE POLICY "Only admins can read config"
ON public.app_config
FOR SELECT
USING (has_role(auth.uid(), 'admin'::app_role));

CREATE POLICY "Only admins can insert config"
ON public.app_config
FOR INSERT
WITH CHECK (has_role(auth.uid(), 'admin'::app_role));

CREATE POLICY "Only admins can update config"
ON public.app_config
FOR UPDATE
USING (has_role(auth.uid(), 'admin'::app_role));

-- Insert default Amazon tag
INSERT INTO public.app_config (key, value)
VALUES ('amazon_associate_tag', 'wishbone05-20')
ON CONFLICT (key) DO NOTHING;

-- Add DELETE policy for latest_gifts (for admin moderation)
CREATE POLICY "Only admins can delete latest gifts"
ON public.latest_gifts
FOR DELETE
USING (has_role(auth.uid(), 'admin'::app_role));

-- Add trigger for app_config updated_at
CREATE TRIGGER update_app_config_updated_at
BEFORE UPDATE ON public.app_config
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();