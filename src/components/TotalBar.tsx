interface TotalBarProps {
  total: number;
  sortOrder: 'high-to-low' | 'low-to-high';
  onSortChange: (value: 'high-to-low' | 'low-to-high') => void;
}

export const TotalBar = ({ total, sortOrder, onSortChange }: TotalBarProps) => {
  const toggleSort = () => {
    onSortChange(sortOrder === 'high-to-low' ? 'low-to-high' : 'high-to-low');
  };

  return (
    <div className="flex justify-between items-center gap-4 mx-4 my-2 mb-3">
      {/* Total */}
      <div className="text-base md:text-base font-medium text-foreground">
        Total: ${total.toFixed(2)}
      </div>

      {/* Sort Toggle Button */}
      <button
        onClick={toggleSort}
        aria-pressed={sortOrder === 'high-to-low'}
        className="BtnSortPrice text-sm md:text-base font-medium px-4 py-2.5 border border-border bg-background hover:bg-accent transition-all active:scale-98"
        style={{ borderRadius: '12px' }}
      >
        {sortOrder === 'high-to-low' ? 'High to Low' : 'Low to High'}
      </button>
    </div>
  );
};
