/**
 * UM Line — the Unique Motorworks icon family.
 *
 * Drawn for this product on one 24 × 24 grid: 1.75 stroke, round caps and
 * joins, 2 px corner radius, optical centre at 12/12. Motifs come from the
 * studio's own work (spray bottle, garage, gauge, polisher) so no icon is a
 * stock glyph. Same props as the previous icon set (size, strokeWidth,
 * className), so every call site keeps working.
 */
import type { LucideIcon } from "lucide-react";
import { forwardRef, type ReactNode, type SVGProps } from "react";

export interface UMIconProps extends Omit<SVGProps<SVGSVGElement>, "ref"> {
  size?: number | string;
  strokeWidth?: number | string;
}

const make = (name: string, body: ReactNode) => {
  const Icon = forwardRef<SVGSVGElement, UMIconProps>(({ size = 24, strokeWidth = 1.75, className, ...rest }, ref) => (
    <svg
      ref={ref}
      xmlns="http://www.w3.org/2000/svg"
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={strokeWidth}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      className={["um-icon", className].filter(Boolean).join(" ")}
      {...rest}
    >
      {body}
    </svg>
  ));
  Icon.displayName = name;
  // Same call signature as the previous icon set, so components typed for it accept these.
  return Icon as unknown as LucideIcon;
};

/* ---------------------------------------------------------------- navigation */

/** Today — the sun rising over the working day's horizon. */
export const UMToday = make("UMToday", (
  <>
    <path d="M3 17.5h18" />
    <path d="M7.5 17.5a4.5 4.5 0 0 1 9 0" />
    <path d="M12 6.5v2.5M5.6 9.6l1.8 1.8M18.4 9.6l-1.8 1.8M3.5 14h1.5M19 14h1.5" />
    <path d="M8 21h8" opacity=".55" />
  </>
));

/** Orders — a job card with its checklist ticks. */
export const UMOrders = make("UMOrders", (
  <>
    <rect x="4.5" y="3.5" width="15" height="17" rx="2.5" />
    <path d="M8 8.5l1.2 1.2L11.5 7.5M8 13.5l1.2 1.2 2.3-2.2" />
    <path d="M14 8.6h2.5M14 13.6h2.5M8 17.5h8.5" />
  </>
));

/** Clients — a person with the car key on the card. */
export const UMClients = make("UMClients", (
  <>
    <rect x="3" y="4.5" width="18" height="15" rx="2.5" />
    <circle cx="9" cy="10.5" r="2.2" />
    <path d="M5.8 16.2a3.4 3.4 0 0 1 6.4 0" />
    <path d="M14.5 9.5h3.5M14.5 12.5h3.5M14.5 15.5h2" />
  </>
));

/** Team — two people, the front one a step ahead. */
export const UMTeam = make("UMTeam", (
  <>
    <circle cx="9" cy="8" r="3" />
    <path d="M3.5 19.5a5.5 5.5 0 0 1 11 0" />
    <path d="M15.5 5.3a3 3 0 0 1 0 5.4M17 14.2a5.5 5.5 0 0 1 3.5 5.3" />
  </>
));

/** Studio — the detailing garage with its roller door. */
export const UMStudio = make("UMStudio", (
  <>
    <path d="M3 10l9-6 9 6" />
    <path d="M5 9v11h14V9" />
    <path d="M8.5 20v-7.5h7V20" />
    <path d="M8.5 15h7M8.5 17.5h7" />
  </>
));

/* ------------------------------------------------------------------ studio */

/** Warehouse — the detailing spray bottle. */
export const UMInventory = make("UMInventory", (
  <>
    <path d="M9 8.5h5.5a1 1 0 0 1 1 1V20a1.5 1.5 0 0 1-1.5 1.5H9.5A1.5 1.5 0 0 1 8 20V9.5a1 1 0 0 1 1-1Z" />
    <path d="M9.5 8.5V6h4v2.5" />
    <path d="M13.5 4h-6l-2 2" />
    <path d="M17.5 4.5h1.5M18 7h2M17.5 9.5h1.5" opacity=".6" />
    <path d="M8 14h7.5" />
  </>
));

/** Price list — a tag with the euro mark. */
export const UMPrices = make("UMPrices", (
  <>
    <path d="M12.6 3.5H19a1.5 1.5 0 0 1 1.5 1.5v6.4a1.5 1.5 0 0 1-.44 1.06l-7.6 7.6a1.5 1.5 0 0 1-2.12 0l-5.4-5.4a1.5 1.5 0 0 1 0-2.12l7.6-7.6a1.5 1.5 0 0 1 1.06-.44Z" />
    <circle cx="16.3" cy="7.7" r="1.2" />
    <path d="M12.8 15.2a2.4 2.4 0 1 1 0-3.4M9.4 13h3" />
  </>
));

/** Requisites — the company document with its seal. */
export const UMRequisites = make("UMRequisites", (
  <>
    <path d="M14 3.5H7A2 2 0 0 0 5 5.5v13A2 2 0 0 0 7 20.5h5" />
    <path d="M14 3.5 19 8.5V11" />
    <path d="M14 3.5v5h5" />
    <path d="M8 9h3M8 12.5h5M8 16h2.5" />
    <circle cx="17" cy="16.5" r="3" />
    <path d="M15.8 19.2l-.6 2.3 1.8-1 1.8 1-.6-2.3" />
  </>
));

/** Sync — phone and laptop exchanging over the loop. */
export const UMSync = make("UMSync", (
  <>
    <rect x="3" y="7" width="6" height="11" rx="1.5" />
    <path d="M5.5 15.5h1" />
    <path d="M13 6.5h7.5v8H13z" />
    <path d="M11.5 17.5h10.5" />
    <path d="M10.5 4.5c2.2-1.4 5-1.4 7 .2M17.5 2.8v2.1h-2" opacity=".7" />
  </>
));

/** Appearance — the light / half / dark disc. */
export const UMAppearance = make("UMAppearance", (
  <>
    <circle cx="12" cy="12" r="8.5" />
    <path d="M12 3.5v17" />
    <path d="M12 3.5a8.5 8.5 0 0 1 0 17Z" fill="currentColor" stroke="none" opacity=".9" />
  </>
));

/** Staff and access — a shield carrying a person. */
export const UMStaff = make("UMStaff", (
  <>
    <path d="M12 3 19.5 5.8v5.4c0 4.6-3.1 8.3-7.5 9.8-4.4-1.5-7.5-5.2-7.5-9.8V5.8Z" />
    <circle cx="12" cy="10" r="2.2" />
    <path d="M8.6 15.6a3.6 3.6 0 0 1 6.8 0" />
  </>
));

/** Role permissions — a key with the matrix of access dots. */
export const UMPermissions = make("UMPermissions", (
  <>
    <circle cx="7.5" cy="12" r="3.5" />
    <path d="M11 12h6.5M15 12v2.5M17.5 12v3" />
    <path d="M19.5 5.5h.01M16.5 5.5h.01M19.5 8.5h.01" strokeWidth={2.6} />
  </>
));

/** Account — the person inside a soft rounded frame. */
export const UMAccount = make("UMAccount", (
  <>
    <rect x="3.5" y="3.5" width="17" height="17" rx="5" />
    <circle cx="12" cy="10" r="3" />
    <path d="M7 18.3a5.6 5.6 0 0 1 10 0" />
  </>
));

/** Reports — bars with the trend running through them. */
export const UMReports = make("UMReports", (
  <>
    <path d="M4 20.5h16" />
    <path d="M6.5 17v-4M11 17V9.5M15.5 17v-6M20 17V6" opacity=".55" />
    <path d="M5 11.5 10 7l4 3 5.5-5.5" />
    <path d="M16.5 4.5h3v3" />
  </>
));

/** Payments — the card with a euro and a return arrow for refunds. */
export const UMPayments = make("UMPayments", (
  <>
    <rect x="2.5" y="5.5" width="19" height="13" rx="2.5" />
    <path d="M2.5 9.5h19" />
    <path d="M14.5 15.2a2 2 0 1 1 0-2.4M11.8 14h2.4" />
    <path d="M5.5 15h3" opacity=".6" />
  </>
));

/** Compliance — the clipboard checklist with its approval tick. */
export const UMCompliance = make("UMCompliance", (
  <>
    <rect x="5" y="4.5" width="14" height="16" rx="2" />
    <path d="M9 4.5V3.5h6v1" />
    <path d="M8.5 10.5h7M8.5 14h4" />
    <path d="M13.5 17.3l1.4 1.4 2.8-2.9" />
  </>
));

/** Data requests — the tray receiving a request. */
export const UMRequests = make("UMRequests", (
  <>
    <path d="M3.5 13.5 6 5.5h12l2.5 8V18A2.5 2.5 0 0 1 18 20.5H6A2.5 2.5 0 0 1 3.5 18Z" />
    <path d="M3.5 13.5h4.5l1.5 2.5h5l1.5-2.5h4.5" />
    <path d="M12 3v7M9.5 7.5 12 10l2.5-2.5" />
  </>
));

/** Security centre — the padlock with its keyhole. */
export const UMSecurity = make("UMSecurity", (
  <>
    <rect x="4.5" y="10.5" width="15" height="10" rx="2.5" />
    <path d="M8 10.5V7.5a4 4 0 0 1 8 0v3" />
    <circle cx="12" cy="14.8" r="1.4" />
    <path d="M12 16.2v1.8" />
  </>
));

/** Active sessions — laptop and phone signed in. */
export const UMSessions = make("UMSessions", (
  <>
    <rect x="3" y="5" width="13" height="9" rx="1.5" />
    <path d="M1.5 17.5h16" />
    <rect x="16.5" y="9" width="5.5" height="10.5" rx="1.3" />
    <path d="M19 17h.5" />
  </>
));

/** Notifications — the bell with the waiting dot. */
export const UMNotifications = make("UMNotifications", (
  <>
    <path d="M6 16.5V11a6 6 0 0 1 9.2-5.1" />
    <path d="M18 11v5.5l1.5 2H4.5l1.5-2" />
    <path d="M10 20.5a2.2 2.2 0 0 0 4 0" />
    <circle cx="18" cy="6" r="2.2" fill="currentColor" stroke="none" />
  </>
));

/** Activity log — the clock turning back over the list. */
export const UMAudit = make("UMAudit", (
  <>
    <path d="M4.5 12a7.5 7.5 0 1 0 2.2-5.3" />
    <path d="M4 4.5v3h3" />
    <path d="M12 8v4.2l2.8 1.8" />
  </>
));

/** Integrations — two plugs meeting. */
export const UMIntegrations = make("UMIntegrations", (
  <>
    <path d="M8.5 15.5 5 19M15.5 8.5 19 5" />
    <path d="M7 10.5 13.5 17l1.5-1.5a3.5 3.5 0 0 0 0-5L13.5 9a3.5 3.5 0 0 0-5 0Z" />
    <path d="M9.2 12.8 7.5 14.5M11.2 14.8 9.5 16.5" opacity=".6" />
    <path d="M14.5 6.5 17.5 9.5" />
  </>
));

/** System health — the dashboard gauge. */
export const UMSystem = make("UMSystem", (
  <>
    <path d="M4.2 17.5a8.5 8.5 0 1 1 15.6 0" />
    <path d="M12 13.5 15.5 9" />
    <circle cx="12" cy="14" r="1.4" fill="currentColor" stroke="none" />
    <path d="M6.5 11.5h.01M8.5 7.8h.01M12 6.5h.01M15.5 7.8h.01M17.5 11.5h.01" strokeWidth={2.4} />
  </>
));

/** Support — the speech bubble with the question. */
export const UMSupport = make("UMSupport", (
  <>
    <path d="M4.5 18.5V7A2.5 2.5 0 0 1 7 4.5h10A2.5 2.5 0 0 1 19.5 7v7.5A2.5 2.5 0 0 1 17 17H8Z" />
    <path d="M10 9.3a2 2 0 0 1 3.9.6c0 1.3-1.9 1.6-1.9 2.6" />
    <path d="M12 14.4h.01" strokeWidth={2.4} />
  </>
));

/** Assistant — the studio's helper: a polisher pad with a spark. */
export const UMAssistant = make("UMAssistant", (
  <>
    <path d="M12 3.5l1.4 3.6L17 8.5l-3.6 1.4L12 13.5l-1.4-3.6L7 8.5l3.6-1.4Z" />
    <path d="M18 14l.7 1.8 1.8.7-1.8.7L18 19l-.7-1.8-1.8-.7 1.8-.7Z" />
    <path d="M6 15.5l.5 1.3 1.3.5-1.3.5L6 19.1l-.5-1.3-1.3-.5 1.3-.5Z" opacity=".7" />
  </>
));
