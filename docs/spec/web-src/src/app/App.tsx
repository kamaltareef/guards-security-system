import { Toaster } from '../components/Toast';
import { Login } from '../features/auth/Login';
import { useSession } from '../features/auth/session';
import { Shell } from './Shell';

export function App() {
  const session = useSession();

  let screen;
  if (session.status === 'loading') screen = <div className="splash"><div className="brand-mark" /></div>;
  else if (session.status === 'signedOut') screen = <Login />;
  else screen = <Shell profile={session.profile} />;

  return (
    <>
      {screen}
      <Toaster />
    </>
  );
}
