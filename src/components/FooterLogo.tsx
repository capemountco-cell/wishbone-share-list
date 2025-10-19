import { useNavigate } from 'react-router-dom';

export const FooterLogo = ({ onClearSession }: { onClearSession: () => void }) => {
  const navigate = useNavigate();

  const handleClick = () => {
    onClearSession();
    navigate('/');
  };

  return (
    <div 
      onClick={handleClick} 
      className="cursor-pointer mt-12 mb-12"
    >
      <img 
        src="/wishbone07.svg" 
        alt="Wishbone" 
        className="h-28 md:h-32 w-auto mx-auto"
      />
    </div>
  );
};
