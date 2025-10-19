import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';

interface TotalBarProps {
  total: number;
  sortOrder: 'high-to-low' | 'low-to-high';
  onSortChange: (value: 'high-to-low' | 'low-to-high') => void;
}

export const TotalBar = ({ total, sortOrder, onSortChange }: TotalBarProps) => {
  return (
    <div className="flex justify-between items-center gap-4 mx-4 my-2 mb-3">
      {/* Total */}
      <div className="text-base md:text-base font-medium text-foreground">
        Total: ${total.toFixed(2)}
      </div>

      {/* Sort Dropdown */}
      <Select value={sortOrder} onValueChange={onSortChange}>
        <SelectTrigger className="w-auto min-w-[160px] text-sm md:text-base font-medium text-foreground border-none bg-transparent">
          <SelectValue />
        </SelectTrigger>
        <SelectContent>
          <SelectItem value="high-to-low">Price: High to Low</SelectItem>
          <SelectItem value="low-to-high">Price: Low to High</SelectItem>
        </SelectContent>
      </Select>
    </div>
  );
};
