import Navbar from "@/components/layout/Navbar";
import { createSupabaseServerClient } from "@/lib/supabaseServer";
import { createSupabaseAdminClient } from "@/lib/supabaseAdmin";
import { getListings } from "@/services/listingsService";
import { getAverageRatingForListings } from "@/services/reviewService";
import type { Metadata } from "next";
import LandingHero from "@/components/features/home/LandingHero";
import LandingCategoryStrip from "@/components/features/home/LandingCategoryStrip";
import LandingCarousel from "@/components/features/home/LandingCarousel";
import LandingHowItWorks from "@/components/features/home/LandingHowItWorks";
import LandingFooter from "@/components/features/home/LandingFooter";
import type { LandingCardItem } from "@/components/features/home/LandingCard";
import type { CityInfo } from "@/lib/eventCategoryMap";
import Link from "next/link";
import { Sparkles } from "lucide-react";

export const metadata: Metadata = {
  title: "ArtRider — Alquila Equipos Creativos para tu Evento",
  description:
    "Marketplace de alquiler de equipos de audio, iluminación y video. Conecta con propietarios verificados y reserva con confianza.",
};

export default async function HomePage() {
  // Auth
  const supabase = await createSupabaseServerClient();
  const { data: { user } } = await supabase.auth.getUser();

  // Listings
  let listings: Awaited<ReturnType<typeof getListings>> = [];
  try { listings = await getListings(); } catch {}

  // Packages
  let packages: { id: string; title: string; daily_price: number; cover_image_url: string | null }[] = [];
  try {
    const admin = createSupabaseAdminClient();
    const { data } = await admin
      .from("packages")
      .select("id, title, daily_price, cover_image_url")
      .eq("is_published", true)
      .is("deleted_at", null)
      .order("created_at", { ascending: false });
    packages = (data ?? []) as typeof packages;
  } catch {}

  // Ratings reales por listing
  let ratingsMap: Record<string, number> = {};
  try {
    const listingIds = listings.map((l) => l.id);
    ratingsMap = await getAverageRatingForListings(listingIds);
  } catch {
    // falla silenciosa — cards muestran "Nuevo"
  }

  // ── Group listings by city (dynamic — new cities auto-appear) ──
  const cityMap = new Map<string, LandingCardItem[]>();
  for (const listing of listings) {
    const addr = Array.isArray(listing.address) ? listing.address[0] : listing.address;
    const rawCity = addr?.city?.trim();
    const city = rawCity ? rawCity.split(",")[0].trim() : "";
    if (!city) continue;
    if (!cityMap.has(city)) cityMap.set(city, []);
    cityMap.get(city)!.push({
      id: listing.id,
      title: listing.title ?? "Equipo sin título",
      category: listing.category,
      cover_image_url: listing.cover_image_url,
      daily_price: listing.daily_price,
      city,
      rating: ratingsMap[listing.id] ?? 0,
      isTop: false,
      href: `/listings/${listing.id}`,
      tipo: "equipo",
    });
  }

  // Cities sorted by listing count desc, min 1 listing to show
  const cities = Array.from(cityMap.entries())
    .filter(([, items]) => items.length >= 1)
    .sort(([, a], [, b]) => b.length - a.length);

  // ── CityInfo[] con coordenadas, conteo y recencia para el buscador ──
  const sevenDaysAgo = Date.now() - 7 * 86_400_000;
  const cityInfos: CityInfo[] = cities.map(([city, items]) => {
    const withCoords = listings.filter(l => {
      const a = Array.isArray(l.address) ? l.address[0] : l.address;
      const c = a?.city ? a.city.split(",")[0].trim() : "";
      return c === city && a.latitude && a.longitude;
    });
    const avgLat = withCoords.length
      ? withCoords.reduce((s, l) => s + (l.address?.latitude ?? 0), 0) / withCoords.length
      : 0;
    const avgLng = withCoords.length
      ? withCoords.reduce((s, l) => s + (l.address?.longitude ?? 0), 0) / withCoords.length
      : 0;
    const state = withCoords[0]?.address?.state ?? city;
    const hasRecent = listings.some(l => {
      const a = Array.isArray(l.address) ? l.address[0] : l.address;
      const c = a?.city ? a.city.split(",")[0].trim() : "";
      return c === city && new Date(l.created_at).getTime() > sevenDaysAgo;
    });
    return { city, state, lat: avgLat, lng: avgLng, count: items.length, hasRecent };
  });

  // ── Packages as LandingCardItem ──
  const packageItems: LandingCardItem[] = packages.slice(0, 8).map(pkg => ({
    id: pkg.id,
    title: pkg.title,
    category: null,
    cover_image_url: pkg.cover_image_url,
    daily_price: pkg.daily_price,
    city: "Ecuador",
    rating: 0,
    isTop: false,
    href: `/packages/${pkg.id}`,
    tipo: "paquete",
  }));

  return (
    <>
      <a
        href="#contenido-principal"
        className="sr-only focus:not-sr-only focus:fixed focus:top-4 focus:left-4 focus:z-[100] focus:rounded-md focus:bg-white focus:px-4 focus:py-2 focus:font-semibold focus:text-black focus:outline-2 focus:outline-offset-2 focus:outline-black"
      >
        Saltar al contenido
      </a>
      <Navbar initialUser={user} />

      <main id="contenido-principal" tabIndex={-1} className="scroll-mt-16">
        {/* Hero */}
        <LandingHero cities={cityInfos} />

        {/* Category strip */}
        <LandingCategoryStrip />

        {/* One carousel per city — fully dynamic */}
        <section id="equipos" className="scroll-mt-16">
          {cities.map(([city, items]) => (
            <LandingCarousel
              key={city}
              title={`Equipos populares en ${city}`}
              viewAllHref={`/explore?city=${encodeURIComponent(city)}`}
              items={items}
            />
          ))}
        </section>

        {/* Packages */}
        {packageItems.length > 0 && (
          <section id="paquetes" className="scroll-mt-16">
            <LandingCarousel
              title="Paquetes destacados"
              subtitle="Combos listos para rentar que ahorran dinero y tiempo"
              viewAllHref="/packages"
              items={packageItems}
            />
          </section>
        )}

        {/* How it works */}
        <LandingHowItWorks />
      </main>

      <LandingFooter />

      {/* Floating Wizard Button */}
      <Link 
        href="/cotizar"
        className="fixed bottom-8 right-8 group z-50 flex items-center gap-3 px-7 py-4 rounded-full bg-black/90 backdrop-blur-md text-white font-medium shadow-2xl hover:shadow-[#875B9A]/30 hover:-translate-y-1 transition-all duration-300 border border-white/10 overflow-hidden"
      >
        <div className="absolute inset-0 bg-gradient-to-r from-[#875B9A]/0 via-[#875B9A]/20 to-purple-600/0 translate-x-[-100%] group-hover:translate-x-[100%] transition-transform duration-1000" />
        <Sparkles className="w-5 h-5 text-purple-400 group-hover:animate-pulse relative z-10" />
        <span className="relative z-10 tracking-wide text-[15px]">Cotiza tu evento gratis</span>
      </Link>
    </>
  );
}
