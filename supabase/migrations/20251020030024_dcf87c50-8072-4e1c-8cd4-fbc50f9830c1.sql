-- Add analytics view for wishlists and shares
CREATE OR REPLACE VIEW analytics_wishlists_created AS
SELECT 
  DATE_TRUNC('day', created_at) as date,
  COUNT(*) as count
FROM lists
GROUP BY DATE_TRUNC('day', created_at)
ORDER BY date DESC;

CREATE OR REPLACE VIEW analytics_shares AS
SELECT 
  DATE_TRUNC('day', shared_at) as date,
  COUNT(*) as count
FROM shares
GROUP BY DATE_TRUNC('day', shared_at)
ORDER BY date DESC;