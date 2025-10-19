import { useNavigate } from 'react-router-dom';

export const HeroLogo = () => {
  const navigate = useNavigate();

  return (
    <div 
      onClick={() => navigate('/')} 
      className="cursor-pointer mb-8"
    >
      <img 
        src="/wishbone07.svg" 
        alt="Wishbone" 
        className="h-40 md:h-45 w-auto mx-auto"
      />
    </div>
  );
};
