-- Create lists table
CREATE TABLE public.lists (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  pin TEXT NOT NULL UNIQUE,
  name TEXT,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Create items table
CREATE TABLE public.items (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  list_id UUID NOT NULL REFERENCES public.lists(id) ON DELETE CASCADE,
  url TEXT NOT NULL,
  title TEXT,
  brand TEXT,
  price NUMERIC(10, 2),
  image_url TEXT,
  status TEXT DEFAULT 'full' CHECK (status IN ('full', 'partial')),
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Enable Row Level Security
ALTER TABLE public.lists ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.items ENABLE ROW LEVEL SECURITY;

-- Lists are completely public - no authentication required
CREATE POLICY "Lists are viewable by everyone" 
ON public.lists 
FOR SELECT 
USING (true);

CREATE POLICY "Anyone can create lists" 
ON public.lists 
FOR INSERT 
WITH CHECK (true);

CREATE POLICY "Anyone can update lists" 
ON public.lists 
FOR UPDATE 
USING (true);

CREATE POLICY "Anyone can delete lists" 
ON public.lists 
FOR DELETE 
USING (true);

-- Items are completely public - no authentication required
CREATE POLICY "Items are viewable by everyone" 
ON public.items 
FOR SELECT 
USING (true);

CREATE POLICY "Anyone can create items" 
ON public.items 
FOR INSERT 
WITH CHECK (true);

CREATE POLICY "Anyone can update items" 
ON public.items 
FOR UPDATE 
USING (true);

CREATE POLICY "Anyone can delete items" 
ON public.items 
FOR DELETE 
USING (true);

-- Create indexes for performance
CREATE INDEX idx_lists_pin ON public.lists(pin);
CREATE INDEX idx_items_list_id ON public.items(list_id);
CREATE INDEX idx_items_status ON public.items(status);

-- Create function to update timestamps
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = public;

-- Create triggers for automatic timestamp updates
CREATE TRIGGER update_lists_updated_at
BEFORE UPDATE ON public.lists
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_items_updated_at
BEFORE UPDATE ON public.items
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();