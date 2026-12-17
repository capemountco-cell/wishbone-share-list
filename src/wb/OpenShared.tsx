// /list/123456: the link in a share invite. Opens the shared list by its PIN, like wishbone://list/123456 in the app.
import { useEffect, useState } from "react";
import { useNavigate, useParams } from "react-router-dom";
import { Gift as GiftIcon } from "lucide-react";
import { errorMessage } from "./api";
import { store } from "./store";
import { C, Chunky, IconBadge, Spinner } from "./ui";

export default function OpenShared({ pin }: { pin: string }) {
  const navigate = useNavigate();
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    let live = true;
    store
      .openShared(pin)
      .then((id) => live && navigate(`/l/${id}`, { replace: true }))
      .catch((e) => live && setError(errorMessage(e)));
    return () => {
      live = false;
    };
  }, [pin, navigate]);
  return (
    <div className="wb" style={{ display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 14, padding: 24, textAlign: "center" }}>
      <IconBadge icon={GiftIcon} tint={C.pinkTint} ink={C.pinkInk} size={72} />
      {error ? (
        <>
          <h1 className="t-title2" style={{ margin: 0 }}>Couldn't open that list</h1>
          <p className="t-body c-muted" style={{ margin: 0, fontWeight: 600 }}>{error}</p>
          <Chunky full={false} onClick={() => navigate("/", { replace: true })}>Go to my wishlists</Chunky>
        </>
      ) : (
        <>
          <h1 className="t-title2" style={{ margin: 0 }}>Opening the wishlist…</h1>
          <span style={{ color: C.primary }}><Spinner /></span>
        </>
      )}
    </div>
  );
}

/** Six digits open a shared list; anything else is a link from the old web app. */
export function ListLink({ Legacy }: { Legacy: React.ComponentType }) {
  const { id = "" } = useParams();
  return /^\d{6}$/.test(id) ? <OpenShared pin={id} /> : <Legacy />;
}
