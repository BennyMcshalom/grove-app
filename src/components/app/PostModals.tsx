"use client";

import { Photo, Video } from "@/components/ui/Media";
import { withTrim } from "@/lib/media-draft";
import { useState, useTransition } from "react";
import { FormError } from "@/components/auth/FormError";
import { Button } from "@/components/ui/Button";
import { Modal } from "@/components/ui/Modal";
import { deletePost, reportContent, updatePost } from "@/lib/post-actions";
import { getConversation } from "@/lib/conversations";
import { REPORT_REASONS, type Post, type ReportReason } from "@/lib/posts";
import { cn } from "@/lib/cn";

/**
 * The post modals — Figma frames 115:6758 (Edit), 115:7248 (Report) and the
 * 115:7207 delete confirmation.
 *
 * All three are the same 660px white card; copy, chips and button labels are
 * Figma's.
 */
function Shell({
  label,
  onClose,
  children,
  header,
}: {
  label: string;
  onClose: () => void;
  children: React.ReactNode;
  header?: React.ReactNode;
}) {
  return (
    <div
      className="fixed inset-0 z-50 flex items-start justify-center scroll-slim overflow-y-auto bg-ink-900/40 p-4 sm:p-8"
      onClick={onClose}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-label={label}
        onClick={(e) => e.stopPropagation()}
        className="my-auto flex w-full max-w-[660px] flex-col gap-6 rounded-2xl bg-surface p-6 sm:p-8"
      >
        <header className="flex items-center justify-between gap-4">
          {header ?? (
            <h2 className="font-display text-2xl font-semibold text-ink-700">
              {label}
            </h2>
          )}
          <button
            type="button"
            onClick={onClose}
            aria-label="Close"
            className="shrink-0 rounded p-3 text-ink-800 transition-colors hover:bg-ivory-200"
          >
            <CloseIcon />
          </button>
        </header>
        {children}
      </div>
    </div>
  );
}

/**
 * Edit post: the words in one box, the way New conversation writes them. The
 * old Root questions ("Where are you in it?") are gone; posts from then that
 * have a headline can still change it, and their stage is left as it was.
 */
export function EditPostModal({
  post,
  onClose,
  onSaved,
}: {
  post: Post;
  onClose: () => void;
  onSaved: (patch: Pick<Post, "title" | "progress" | "body">) => void;
}) {
  const hadTitle = Boolean(post.title);
  const [title, setTitle] = useState(post.title ?? "");
  const [body, setBody] = useState(post.body ?? "");
  const [error, setError] = useState<string>();
  const [saving, startSaving] = useTransition();
  const [cover] = post.media;
  const empty = !title.trim() && !body.trim() && !cover;
  const prompt = getConversation(post.conversation)?.prompt ?? "What's on your mind?";

  return (
    <Shell label="Edit post" onClose={onClose}>
      {cover && (
        <div className="relative h-[200px] w-full overflow-hidden rounded-xl bg-ivory-200 sm:h-[280px]">
          {cover.kind === "photo" ? (
            <Photo src={cover.src} alt="" fill unoptimized className="object-cover" />
          ) : (
            <Video
              src={withTrim(cover.src, cover.trimStart, cover.trimEnd)}
              controls
              playsInline
              className="absolute inset-0 size-full object-cover"
            />
          )}
        </div>
      )}

      <form
        className="flex flex-col gap-4"
        onSubmit={(e) => {
          e.preventDefault();
          if (empty) return;
          setError(undefined);
          startSaving(async () => {
            const patch = { title: title.trim() || null, progress: post.progress, body: body.trim() || null };
            const result = await updatePost(post.id, {
              title: patch.title ?? "",
              progress: patch.progress,
              body: patch.body ?? "",
            });
            if (result.error) setError(result.error);
            else onSaved(patch);
          });
        }}
      >
        {hadTitle && (
          <textarea
            aria-label="Headline"
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            rows={2}
            maxLength={500}
            placeholder="Headline"
            className={cn(EDIT_FIELD, "font-semibold")}
          />
        )}
        <textarea
          aria-label="Your post"
          value={body}
          onChange={(e) => setBody(e.target.value)}
          rows={5}
          maxLength={4000}
          placeholder={prompt}
          className={EDIT_FIELD}
        />

        <FormError message={error} />

        <div className="flex items-center justify-end gap-3">
          <Button variant="secondary" size="sm" type="button" onClick={onClose}>
            Cancel
          </Button>
          <Button size="sm" type="submit" loading={saving} disabled={empty}>
            Save changes
          </Button>
        </div>
      </form>
    </Shell>
  );
}

/** The composer's text box. 16px, so phones don't zoom in on it. */
const EDIT_FIELD =
  "w-full resize-none rounded-xl border border-ink-50 bg-ivory-100 px-4 py-3 font-sans text-[16px] leading-relaxed text-ink-700 outline-none placeholder:text-ink-300 focus:border-primary-200 focus:shadow-[0px_0px_0px_4px_rgba(249,189,152,0.25)]";

/**
 * Report this — Figma 115:7248 / 599:22903. Also reports a person from their
 * profile or a chat. Once sent it turns into the "Report submitted"
 * confirmation (PRD catalog, Cross: Report submitted); "Done" hands back to
 * the caller through `onReported`.
 */
export function ReportPostModal({
  postId,
  targetType = "post",
  onClose,
  onReported,
  title = "Report this",
  quiet = false,
}: {
  postId: string;
  targetType?: "post" | "profile" | "message";
  onClose: () => void;
  onReported: () => void;
  /** "Report this profile" on Home's match cards (1689:44028). */
  title?: string;
  /** Bonds and Home confirm with a toast instead of the "Report submitted" card. */
  quiet?: boolean;
}) {
  const [reason, setReason] = useState<ReportReason | null>(null);
  const [details, setDetails] = useState("");
  const [error, setError] = useState<string>();
  const [sending, startSending] = useTransition();
  const [sent, setSent] = useState(false);

  if (sent) return <ReportSubmittedModal onDone={onReported} />;

  return (
    <Shell label={title} onClose={onClose}>
      <form
        className="flex flex-col gap-8"
        onSubmit={(e) => {
          e.preventDefault();
          if (!reason) return;
          setError(undefined);
          startSending(async () => {
            const result = await reportContent(targetType, postId, reason, details);
            if (result.error) setError(result.error);
            else if (quiet) onReported();
            else setSent(true);
          });
        }}
      >
        <div className="flex flex-col gap-6">
          <fieldset className="flex flex-col gap-4">
            <legend className="font-sans text-sm font-medium text-ink-500">
              WHAT&rsquo;S WRONG WITH IT?
            </legend>
            <div className="flex flex-wrap items-center gap-4">
              {REPORT_REASONS.map((option) => (
                <button
                  key={option.value}
                  type="button"
                  aria-pressed={reason === option.value}
                  onClick={() => setReason(option.value)}
                  className={cn(
                    "rounded-full px-4 py-2 font-sans text-base font-medium transition-colors",
                    reason === option.value
                      ? "bg-primary-500 text-white"
                      : "bg-primary-50 text-primary-600 hover:bg-primary-100",
                  )}
                >
                  {option.label}
                </button>
              ))}
            </div>
          </fieldset>

          <label className="flex flex-col gap-1.5">
            <span className="font-sans text-sm font-medium text-ink-500">
              ANYTHING ELSE WE SHOULD KNOW? (OPTIONAL)
            </span>
            <textarea
              rows={4}
              maxLength={2000}
              value={details}
              onChange={(e) => setDetails(e.target.value)}
              className={cn(FIELD, "h-[131px]")}
            />
          </label>
        </div>

        <div className="flex flex-col gap-3 border-t border-ink-50 pt-6">
          <FormError message={error} />
          <Button size="sm" fullWidth type="submit" disabled={!reason} loading={sending}>
            Submit Report
          </Button>
        </div>
      </form>
    </Shell>
  );
}

/**
 * "Report submitted" — PRD catalog, Cross: Report submitted. The clear next
 * step the PRD asks for, and nothing about who will review it.
 */
export function ReportSubmittedModal({ onDone }: { onDone: () => void }) {
  return (
    <Modal label="Report submitted" onClose={onDone} width="max-w-[480px]" className="gap-4">
      <div className="flex flex-col gap-2" role="status">
        <h2 className="font-display text-xl font-semibold text-ink-800">Report submitted</h2>
        <p className="font-sans text-sm text-ink-300">
          Thanks for flagging this. Our safety team reviews every report and will follow up if we
          need anything else from you.
        </p>
      </div>
      <Button size="sm" fullWidth onClick={onDone} autoFocus>
        Done
      </Button>
    </Modal>
  );
}

/** "Are you sure you want to delete this post?" — Figma alert 115:7207. */
export function DeletePostModal({
  postId,
  onClose,
  onDeleted,
}: {
  postId: string;
  onClose: () => void;
  onDeleted: () => void;
}) {
  const [error, setError] = useState<string>();
  const [deleting, startDeleting] = useTransition();

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-ink-900/40 p-4"
      onClick={onClose}
    >
      <div
        role="alertdialog"
        aria-modal="true"
        aria-label="Delete this post?"
        onClick={(e) => e.stopPropagation()}
        className="flex w-full max-w-[400px] gap-4 rounded-lg border border-destructive-60 bg-destructive-5 p-4"
      >
        <ErrorIcon />
        <div className="flex flex-1 flex-col gap-2">
          <p className="font-sans text-base font-semibold text-ink-700">
            Are you sure you want to delete this post?
          </p>
          <p className="font-sans text-sm text-ink-400">
            {error ??
              "This action can’t be undone. Your post and its comments will be permanently removed."}
          </p>
          <div className="flex gap-4 pt-1">
            <button
              type="button"
              disabled={deleting}
              onClick={() => {
                setError(undefined);
                startDeleting(async () => {
                  const result = await deletePost(postId);
                  if (result.error) setError(result.error);
                  else onDeleted();
                });
              }}
              className="rounded-full bg-destructive-60 px-4 py-2 font-ui text-sm font-medium text-white transition-opacity hover:opacity-90 disabled:opacity-60"
            >
              {deleting ? "Deleting…" : "Delete"}
            </button>
            <button
              type="button"
              onClick={onClose}
              className="rounded-full px-4 py-2 font-ui text-sm font-medium text-ink-400 transition-colors hover:bg-surface"
            >
              Cancel
            </button>
          </div>
        </div>
        <button
          type="button"
          onClick={onClose}
          aria-label="Close"
          className="h-fit shrink-0 text-ink-400 transition-colors hover:text-ink-600"
        >
          <CloseIcon />
        </button>
      </div>
    </div>
  );
}

const FIELD =
  "w-full resize-y rounded-lg bg-ivory-100 px-3.5 py-2.5 font-sans text-base text-ink-500 shadow-[0px_1px_2px_0px_rgba(0,0,0,0.05)] outline-none placeholder:text-ink-200 focus:shadow-[0px_0px_0px_4px_rgba(249,189,152,0.25)]";

function CloseIcon() {
  return (
    <svg viewBox="0 0 16 16" fill="none" className="size-5" aria-hidden="true">
      <path
        d="m3.5 3.5 9 9m0-9-9 9"
        stroke="currentColor"
        strokeWidth="1.6"
        strokeLinecap="round"
      />
    </svg>
  );
}

function ErrorIcon() {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      className="size-6 shrink-0 text-destructive-60"
      aria-hidden="true"
    >
      <circle cx="12" cy="12" r="9" stroke="currentColor" strokeWidth="1.6" />
      <path
        d="M12 7.5v5.5"
        stroke="currentColor"
        strokeWidth="1.6"
        strokeLinecap="round"
      />
      <circle cx="12" cy="16.2" r="1" fill="currentColor" />
    </svg>
  );
}
