import { createClient } from '@supabase/supabase-js';
import { getPublicEnv } from './env.js';

/**
 * Browser Supabase client using public anon key only.
 * Security: never add service-role keys or DB passwords to frontend env/code.
 */
const { supabaseUrl, supabaseAnonKey } = getPublicEnv();

export const supabase =
  supabaseUrl && supabaseAnonKey
    ? createClient(supabaseUrl, supabaseAnonKey, {
        auth: {
          persistSession: true,
          autoRefreshToken: true,
          detectSessionInUrl: true,
          flowType: 'pkce',
        },
      })
    : null;

export function getSupabaseClient() {
  return supabase;
}
