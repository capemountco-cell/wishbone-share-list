-- Create latest_gifts table for displaying recent wishlist additions
CREATE TABLE public.latest_gifts (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  title TEXT,
  price NUMERIC,
  image_url TEXT,
  merchant TEXT,
  product_url TEXT NOT NULL,
  list_id UUID,
  has_image BOOLEAN DEFAULT true,
  added_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Enable Row Level Security
ALTER TABLE public.latest_gifts ENABLE ROW LEVEL SECURITY;

-- Create policies for public access
CREATE POLICY "Latest gifts are viewable by everyone" 
ON public.latest_gifts 
FOR SELECT 
USING (true);

CREATE POLICY "Anyone can create latest gifts" 
ON public.latest_gifts 
FOR INSERT 
WITH CHECK (true);

-- Create index for faster queries
CREATE INDEX idx_latest_gifts_added_at ON public.latest_gifts(added_at DESC);

-- Add trigger for updated_at if needed in future
CREATE TRIGGER update_latest_gifts_updated_at
BEFORE UPDATE ON public.latest_gifts
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();