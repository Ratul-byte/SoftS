import { createBrowserClient } from "@supabase/ssr";
import { supabaseAnonKey, supabaseUrl } from "./env";

/** Supabase client for Client Components. Subject to Row Level Security. */
export function createClient() {
  return createBrowserClient(supabaseUrl, supabaseAnonKey);
}
