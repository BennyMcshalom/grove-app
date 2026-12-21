import { getConversation, type Conversation } from "@/lib/conversations";

/**
 * The one reaction a post takes, and its replies with it: Agree on
 * Unfiltered, Relate on everything else. (Stored as a root in the database.)
 */
export function reactionLabel(conversation: Conversation | null | undefined) {
  return getConversation(conversation)?.rootLabel ?? "Relate";
}

/** Thumb for Agree, heart for Relate. Fills its container. */
export function ReactionIcon({
  conversation,
  filled = false,
}: {
  conversation: Conversation | null | undefined;
  filled?: boolean;
}) {
  return (
    <svg viewBox="0 0 24 24" className="size-full" aria-hidden="true" fill={filled ? "currentColor" : "none"}>
      <path
        d={
          conversation === "unfiltered"
            ? "M7.5 10.5V19h-3v-8.5h3Zm0 0 3.6-6a1.8 1.8 0 0 1 3.3 1.3l-.9 3.7h4.6a2 2 0 0 1 2 2.4l-1.3 5.6a2 2 0 0 1-2 1.5H7.5"
            : "M12 19.5s-7.5-4.4-7.5-10A4.2 4.2 0 0 1 12 7a4.2 4.2 0 0 1 7.5 2.5c0 5.6-7.5 10-7.5 10Z"
        }
        stroke="currentColor"
        strokeWidth={1.7}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}
