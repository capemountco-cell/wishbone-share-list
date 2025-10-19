import { useState } from 'react';

interface InputBarProps {
  onAddItem: (url: string) => void;
  isAdding?: boolean;
}

export const InputBar = ({ onAddItem, isAdding }: InputBarProps) => {
  const [url, setUrl] = useState('');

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
          className="InputContainer flex gap-2"
          style={{
            border: '1px solid #E0E0E0',
            borderRadius: '12px',
            background: '#FAFAFA',
            boxShadow: 'none',
            padding: '12px',
          }}
        >
          <input
            type="url"
            placeholder="Paste a link from any site"
            value={url}
            onChange={(e) => setUrl(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && !isAdding && handlePaste()}
            disabled={isAdding}
            className="InputProductURL"
            style={{
              border: 'none',
              outline: 'none',
              boxShadow: 'none',
              background: 'transparent',
              width: '100%',
              padding: '0 2px',
              fontSize: '16px',
              color: '#333',
            }}
            onFocus={(e) => {
              e.target.style.boxShadow = 'inset 0 0 0 1px #B97C88';
            }}
            onBlur={(e) => {
              e.target.style.boxShadow = 'none';
            }}
          />
          <button
            onClick={handlePaste}
            disabled={!url.trim() || isAdding}
            className="BtnAddProduct"
            style={{
              border: 'none',
              background: '#B97B89',
              color: '#FFFFFF',
              fontWeight: '500',
              borderRadius: '12px',
              padding: '12px 18px',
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
