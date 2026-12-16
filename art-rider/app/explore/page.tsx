import type { Metadata } from "next";
import { Suspense } from "react";
import { getListings } from "@/services/listingsService";
import { getAverageRatingForListings } from "@/services/reviewService";
import { createSupabaseServerClient } from "@/lib/supabaseServer";
import Navbar from "@/components/layout/Navbar";
import ExploreClient from "@/components/explore/ExploreClient";

export const metadata: Metadata = {
  title: "Explorar Equipos | ArtRider",
  description: "Explora equipos de alquiler en el mapa interactivo de ArtRider.",
};

export default async function ExplorePage(props: {
  searchParams: Promise<{ city?: string; category?: string; q?: string; eventType?: string; start?: string; end?: string }>;
}) {
  const listingsRequest = getListings();
  const [searchParams, { data: { user } }, listings, ratingsMap] = await Promise.all([
    props.searchParams,
    createSupabaseServerClient().then((supabase) => supabase.auth.getUser()),
    listingsRequest,
    listingsRequest.then((items) => getAverageRatingForListings(items.map((item) => item.id))),
  ]);

  const listingsWithRatings = listings.map(l => ({ ...l, rating: ratingsMap[l.id] ?? 0 }));

  return (
    <div className="flex flex-col h-screen overflow-hidden bg-white">
      <Navbar initialUser={user} />
      <Suspense>
        <ExploreClient
          listings={listingsWithRatings}
          initialCity={searchParams.city}
          initialCategory={searchParams.category}
          initialQuery={searchParams.q}
          initialEventType={searchParams.eventType}
          initialStart={searchParams.start}
          initialEnd={searchParams.end}
        />
      </Suspense>
    </div>
  );
}
