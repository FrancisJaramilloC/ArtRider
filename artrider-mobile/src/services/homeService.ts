import { getListings, getListingRatings } from './catalogService';
import { getPublishedPackages } from './packagesService';
import { buildExploreItems, type ExploreItem } from './exploreService';
import { cityKey, cityLabel } from '@/utils/city';

export type HomeCardItem = {
    id: string;
    title: string;
    category: string | null;
    cover_image_url: string | null;
    daily_price: number;
    city: string | null;
    rating: number;
    href: string;
    tipo: 'equipo' | 'paquete';
};

export type CityGroup = {
    city: string;
    items: HomeCardItem[];
};

export type HomeData = {
    cityGroups: CityGroup[];
    packages: HomeCardItem[];
    exploreItems: ExploreItem[];
};

export async function getHomeData(): Promise<HomeData> {
    const listingsRequest = getListings();
    const [listings, rawPackages, ratings] = await Promise.all([
        listingsRequest,
        getPublishedPackages(),
        listingsRequest.then((items) => getListingRatings(items.map((item) => item.id))),
    ]);

    // Agrupar por ciudad — igual que la web, dinámico según lo que exista
    const cityMap = new Map<string, CityGroup>();
    for (const listing of listings) {
        const rawCity = listing.address?.city?.trim();
        if (!rawCity) continue;
        // «Loja» y «Loja, Ecuador» son la misma ciudad: se agrupa por clave normalizada.
        const city = cityLabel(rawCity);
        const key = cityKey(rawCity);
        const group = cityMap.get(key) ?? { city, items: [] };
        cityMap.set(key, group);
        group.items.push({
            id: listing.id,
            title: listing.title ?? 'Equipo sin título',
            category: listing.category,
            cover_image_url: listing.cover_image_url,
            daily_price: listing.daily_price,
            city,
            rating: ratings[listing.id] ?? 0,
            href: `/listing/${listing.id}`,
            tipo: 'equipo',
        });
    }

    // Ordenado por cantidad de equipos, ciudades con al menos 1
    const cityGroups: CityGroup[] = Array.from(cityMap.values())
        .filter((group) => group.items.length >= 1)
        .sort((a, b) => b.items.length - a.items.length);

    const packages: HomeCardItem[] = rawPackages.map((pkg) => ({
        id: pkg.id,
        title: pkg.title,
        category: null,
        cover_image_url: pkg.cover_image_url,
        daily_price: pkg.daily_price,
        city: pkg.city,
        rating: 0,
        href: `/package/${pkg.id}`,
        tipo: 'paquete',
    }));

    return { cityGroups, packages, exploreItems: buildExploreItems(listings, rawPackages) };
}
