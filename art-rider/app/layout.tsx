import type { Metadata } from "next";
import { Inter } from "next/font/google";
import "./globals.css";
import BackButton from "@/components/BackButton";
import { NotificationProvider } from "@/contexts/NotificationContext";
import { CartProvider } from "@/contexts/CartContext";

// Configuración de fuentes
const inter = Inter({
  variable: "--font-inter",
  subsets: ["latin"],
});

//  Metadata de la aplicación
export const metadata: Metadata = {
  title: "ArtRider — Alquila Equipos Creativos para tu Evento",
  description:
    "Marketplace de alquiler de equipos de audio, iluminación y video con propietarios verificados.",
};

//  Componente de la estructura de la página principal
export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html
      lang="es"
      data-scroll-behavior="smooth"
      className={`${inter.variable} h-full antialiased`}
    >
      <body className="min-h-full flex flex-col bg-white">
        <CartProvider>
          <NotificationProvider>
            <BackButton />
            {children}
          </NotificationProvider>
        </CartProvider>
      </body>
    </html>
  );
}
