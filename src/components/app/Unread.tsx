"use client";

import { createContext, useCallback, useContext, useMemo, useRef, useState } from "react";
import { PAUSED_KINDS } from "@/lib/notifications";
import { useRealtimeChannel } from "@/lib/supabase/use-channel";

/** Called with the new notification's id (and kind) as it arrives. */
type ArrivalListener = (notificationId: string, kind: string | null) => void;

/**
 * The bell's unread count: starts from the server's number and goes up as new
 * notifications arrive over Realtime, until the panel is opened. The same one
 * subscription tells listeners (the in-app popups) what just arrived.
 */
const UnreadContext = createContext<{
  unread: number;
  clear: () => void;
  onArrival: (listener: ArrivalListener) => () => void;
}>({
  unread: 0,
  clear: () => {},
  onArrival: () => () => {},
});

export function UnreadProvider({
  userId,
  initial,
  children,
}: {
  userId: string;
  initial: number;
  children: React.ReactNode;
}) {
  const [unread, setUnread] = useState(initial);
  const listeners = useRef(new Set<ArrivalListener>());

  useRealtimeChannel(
    (supabase) =>
      supabase
        .channel(`notifications:${userId}`)
        .on(
          "postgres_changes",
          { event: "INSERT", schema: "public", table: "notifications", filter: `user_id=eq.${userId}` },
          (payload) => {
            const { id, kind } = payload.new as { id?: unknown; kind?: unknown };
            // Paused nudges don't ring the bell or pop up.
            if (typeof kind === "string" && PAUSED_KINDS.includes(kind)) return;
            setUnread((n) => n + 1);
            if (typeof id === "string")
              for (const listener of listeners.current) listener(id, typeof kind === "string" ? kind : null);
          },
        )
        .subscribe(),
    [userId],
  );

  const clear = useCallback(() => setUnread(0), []);
  const onArrival = useCallback((listener: ArrivalListener) => {
    listeners.current.add(listener);
    return () => {
      listeners.current.delete(listener);
    };
  }, []);
  const value = useMemo(() => ({ unread, clear, onArrival }), [unread, clear, onArrival]);
  return <UnreadContext.Provider value={value}>{children}</UnreadContext.Provider>;
}

export function useUnread() {
  return useContext(UnreadContext);
}
