import { useState, useRef } from 'react';

interface InputBarProps {
  onAddItem: (url: string) => void;
  isAdding?: boolean;
}

export const InputBar = ({ onAddItem, isAdding }: InputBarProps) => {
  const [url, setUrl] = useState('');
  const [isFocused, setIsFocused] = useState(false);
  const inputRef = useRef<HTMLInputElement>(null);

  const handlePaste = () => {
    if (url.trim() && !isAdding) {
      onAddItem(url.trim());
      setUrl('');
    }
  };

  return (
    <div 
      className="fixed bottom-0 left-0 right-0 z-40"
      style={{ paddingBottom: 'env(safe-area-inset-bottom)' }}
    >
      <div className="max-w-[680px] mx-auto px-4 pb-4">
        <div 
          className="InputContainer flex gap-2 cursor-text transition-all"
          onClick={() => inputRef.current?.focus()}
          style={{
            border: isFocused ? '1px solid #7E2035' : '1px solid #D7D7D7',
            borderRadius: '12px',
            background: '#FFFFFF',
            boxShadow: isFocused ? '0 0 0 4px rgba(126,32,53,0.12)' : 'none',
            padding: '8px',
            minHeight: '60px',
          }}
        >
          <input
            ref={inputRef}
            type="url"
            placeholder="Paste a link from any site"
            value={url}
            onChange={(e) => setUrl(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && !isAdding && handlePaste()}
            onFocus={() => setIsFocused(true)}
            onBlur={() => setIsFocused(false)}
            disabled={isAdding}
            className="InputProductURL"
            style={{
              border: 'none',
              outline: 'none',
              boxShadow: 'none',
              background: 'transparent',
              width: '100%',
              padding: '12px 10px',
              fontSize: '16px',
              color: '#333',
            }}
          />
          <button
            onClick={handlePaste}
            disabled={!url.trim() || isAdding}
            className="BtnAddProduct"
            style={{
              border: 'none',
              background: '#7E2035',
              color: '#FFFFFF',
              fontWeight: '500',
              borderRadius: '12px',
              padding: '0 16px',
              height: '44px',
              cursor: !url.trim() || isAdding ? 'not-allowed' : 'pointer',
              opacity: !url.trim() || isAdding ? 0.5 : 1,
            }}
          >
            {isAdding ? 'Adding...' : 'Paste'}
          </button>
        </div>
      </div>
    </div>
  );
};
