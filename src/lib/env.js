/**
 * Public frontend environment placeholders for the Phase 1 scaffold.
 *
 * Security: only VITE_* values are readable in browser code. Never place
 * service-role keys or other secrets in frontend environment variables.
 * This module does not create a Supabase client or make network calls.
 */
export function getPublicEnv() {
  return {
    supabaseUrl: import.meta.env.VITE_SUPABASE_URL || '',
    supabaseAnonKey: import.meta.env.VITE_SUPABASE_ANON_KEY || '',
  };
}

export function hasSupabasePublicConfig() {
  const { supabaseUrl, supabaseAnonKey } = getPublicEnv();
  return Boolean(supabaseUrl && supabaseAnonKey);
}
