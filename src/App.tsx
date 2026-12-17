import { Toaster } from "@/components/ui/toaster";
import { Toaster as Sonner } from "@/components/ui/sonner";
import { TooltipProvider } from "@/components/ui/tooltip";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { BrowserRouter, Routes, Route } from "react-router-dom";
import { ErrorBoundary } from "./components/ErrorBoundary";
import List from "./pages/List";
import Home from "./wb/Home";
import ListScreen from "./wb/ListScreen";
import { ListLink } from "./wb/OpenShared";
import { ToastOverlay } from "./wb/ui";
import "./wb/wb.css";
import Admin from "./pages/Admin";
import NotFound from "./pages/NotFound";

const queryClient = new QueryClient();

const App = () => (
  <ErrorBoundary>
    <QueryClientProvider client={queryClient}>
      <TooltipProvider>
        <Toaster />
        <Sonner />
        <ToastOverlay />
        <BrowserRouter>
          <Routes>
            <Route path="/" element={<Home />} />
            <Route path="/l/:id" element={<ListScreen />} />
            {/* /list/123456 opens a shared list by PIN; older /list/<uuid> links open the legacy page. */}
            <Route path="/list/:id" element={<ListLink Legacy={List} />} />
            <Route path="/admin" element={<Admin />} />
            {/* ADD ALL CUSTOM ROUTES ABOVE THE CATCH-ALL "*" ROUTE */}
            <Route path="*" element={<NotFound />} />
          </Routes>
        </BrowserRouter>
      </TooltipProvider>
    </QueryClientProvider>
  </ErrorBoundary>
);

export default App;
