import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { lazy, Suspense } from "react";
import { BrowserRouter, Routes, Route } from "react-router-dom";

import { Toaster } from "@/components/ui/sonner";
import { TooltipProvider } from "@/components/ui/tooltip";
import { StoreProvider } from "@/lib/store";

import Index from "./pages/Index";
import NotFound from "./pages/NotFound";

// The client-facing pages load on their own, so the studio app stays as fast as before.
const BookingPage = lazy(() => import("./public/BookingPage"));
const ReportPage = lazy(() => import("./public/ReportPage"));
const StudioPage = lazy(() => import("./public/StudioPage"));
const CertificatePage = lazy(() => import("./public/DocumentPages").then((m) => ({ default: m.CertificatePage })));
const GiftPage = lazy(() => import("./public/DocumentPages").then((m) => ({ default: m.GiftPage })));
const PackagePage = lazy(() => import("./public/DocumentPages").then((m) => ({ default: m.PackagePage })));

const queryClient = new QueryClient();

/**
 * Unique Detailing Ops — the studio's operations system on the web.
 *
 * The store is the single source of truth for orders, clients, warehouse,
 * shifts and the signed-in account, exactly as on iOS. React Query stays at the
 * top so any future server state slots in without moving providers.
 */
const App = () => (
  <QueryClientProvider client={queryClient}>
    <StoreProvider>
      <TooltipProvider>
        <Toaster />
        <BrowserRouter future={{ v7_startTransition: true, v7_relativeSplatPath: true }}>
          <Suspense fallback={<div className="min-h-[100dvh] bg-canvas" />}>
          <Routes>
            <Route path="/" element={<Index />} />
            <Route path="/book" element={<BookingPage />} />
            <Route path="/studio" element={<StudioPage />} />
            <Route path="/r/:token" element={<ReportPage />} />
            <Route path="/c/:token" element={<CertificatePage />} />
            <Route path="/g/:token" element={<GiftPage />} />
            <Route path="/p/:token" element={<PackagePage />} />
            <Route path="*" element={<NotFound />} />
          </Routes>
          </Suspense>
        </BrowserRouter>
      </TooltipProvider>
    </StoreProvider>
  </QueryClientProvider>
);

export default App;
