import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { isSupabaseConfigured, supabaseAnonKey, supabaseUrl } from "./env";
import type { CookieOptions } from "@supabase/ssr";

/** Pages anyone may open without an account. Everything else requires a signed-in email user. */
const PUBLIC_PATHS = new Set(["/", "/login", "/signup", "/forgot-password"]);
const PUBLIC_PREFIXES = ["/auth/"];

function isPublic(pathname: string) {
  return PUBLIC_PATHS.has(pathname) || PUBLIC_PREFIXES.some((p) => pathname.startsWith(p));
}

/**
 * Refreshes the Supabase session cookie and enforces authentication.
 * When Supabase is not configured the app stays in offline demo mode (no gate).
 */
export async function updateSession(request: NextRequest) {
  let response = NextResponse.next({ request });
  if (!isSupabaseConfigured) return response;

  const supabase = createServerClient(supabaseUrl, supabaseAnonKey, {
    cookies: {
      getAll() {
        return request.cookies.getAll();
      },
      setAll(cookiesToSet: { name: string; value: string; options: CookieOptions }[]) {
        cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
        response = NextResponse.next({ request });
        cookiesToSet.forEach(({ name, value, options }) => response.cookies.set(name, value, options));
      },
    },
  });

  // Validates the token with Supabase Auth (never trust an unverified cookie) and refreshes it.
  const { data: { user } } = await supabase.auth.getUser();
  const signedIn = Boolean(user && !user.is_anonymous); // anonymous sessions do not count
  const { pathname, search } = request.nextUrl;

  const redirectTo = (url: URL) => {
    const redirect = NextResponse.redirect(url);
    response.cookies.getAll().forEach((c) => redirect.cookies.set(c)); // keep refreshed auth cookies
    return redirect;
  };

  if (!signedIn && !isPublic(pathname)) {
    if (pathname.startsWith("/api/")) {
      return NextResponse.json({ error: "Authentication required" }, { status: 401 });
    }
    const url = request.nextUrl.clone();
    url.pathname = "/login";
    url.search = "";
    url.searchParams.set("next", pathname + search);
    return redirectTo(url);
  }

  if (signedIn && (pathname === "/login" || pathname === "/signup")) {
    const url = request.nextUrl.clone();
    url.pathname = "/quest";
    url.search = "";
    return redirectTo(url);
  }

  if (signedIn && pathname === "/researcher") {
    const researcherEmail = user?.email?.toLowerCase() === "triozentlab@gmail.com";
    if (!researcherEmail) {
      const url = request.nextUrl.clone();
      url.pathname = "/quest";
      url.search = "";
      return redirectTo(url);
    }
  }

  return response;
}
