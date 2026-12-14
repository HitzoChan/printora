import { useEffect, useMemo, useState } from 'react';
import { getSupabaseClient } from '../../lib/supabaseClient.js';
import { AuthContext } from './authContext.js';

export function AuthProvider({ children }) {
  const supabase = getSupabaseClient();
  const [session, setSession] = useState(null);
  const [user, setUser] = useState(null);
  const [loading, setLoading] = useState(Boolean(supabase));
  const [passwordRecoveryReady, setPasswordRecoveryReady] = useState(false);
  const [configError, setConfigError] = useState(
    supabase
      ? ''
      : 'Supabase public configuration is missing. Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in a local environment file.',
  );

  useEffect(() => {
    if (!supabase) return undefined;

    let mounted = true;

    supabase.auth
      .getSession()
      .then(({ data, error }) => {
        if (!mounted) return;
        if (error) {
          setConfigError(error.message);
          setSession(null);
          setUser(null);
          return;
        }
        setSession(data.session ?? null);
        setUser(data.session?.user ?? null);
      })
      .finally(() => {
        if (mounted) setLoading(false);
      });

    const {
      data: { subscription },
    } = supabase.auth.onAuthStateChange((event, nextSession) => {
      setSession(nextSession ?? null);
      setUser(nextSession?.user ?? null);
      if (event === 'PASSWORD_RECOVERY') {
        setPasswordRecoveryReady(true);
      }
      if (event === 'SIGNED_OUT') {
        setPasswordRecoveryReady(false);
      }
      setLoading(false);
    });

    return () => {
      mounted = false;
      subscription.unsubscribe();
    };
  }, [supabase]);

  const value = useMemo(
    () => ({
      supabase,
      session,
      user,
      loading,
      configError,
      isConfigured: Boolean(supabase),
      passwordRecoveryReady,
      setPasswordRecoveryReady,
    }),
    [supabase, session, user, loading, configError, passwordRecoveryReady],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}
