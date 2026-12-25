import { Check, Copy, ExternalLink, FileBadge2, MessageCircle, Sparkles } from "lucide-react";
import { useEffect, useState } from "react";

import { BrandCard, SecondaryButton, SectionHeader } from "@/components/brand";
import { internationalPhone } from "@/components/ContactActions";
import { L10n, type Job } from "@/lib/domain";
import {
  certificateMessage,
  certificateUrl,
  guessProduct,
  linkErrorText,
  linksAvailable,
  listLinks,
  publishCertificate,
  publishReport,
  reportMessage,
  reportUrl,
  warrantyProducts,
  type WarrantyProduct,
} from "@/lib/publicLinks";
import { cn } from "@/lib/utils";

const firstName = (full: string) => full.trim().split(/\s+/)[0] ?? "";

/**
 * "For the client": the photo report page and the warranty certificate, each
 * published by the server from the stored order and sent in one tap.
 */
export function ClientLinksCard({ job }: { job: Job }) {
  const [report, setReport] = useState<string | null>(null);
  const [certificate, setCertificate] = useState<{ url: string; number: string } | null>(null);
  const [product, setProduct] = useState<WarrantyProduct>(() => guessProduct(job.service));
  const [years, setYears] = useState(() => warrantyProducts().find((p) => p.id === guessProduct(job.service))?.years ?? 1);
  const [busy, setBusy] = useState<"" | "report" | "certificate">("");
  const [error, setError] = useState("");

  // Links made earlier for this order (on any device) are shown straight away.
  useEffect(() => {
    if (!linksAvailable()) return;
    let alive = true;
    listLinks("", job.id)
      .then((links) => {
        if (!alive) return;
        const madeReport = links.find((link) => link.kind === "report" && !link.revoked);
        if (madeReport) setReport(reportUrl(madeReport.token));
        const madeCertificate = links.find((link) => link.kind === "certificate" && !link.revoked);
        if (madeCertificate) setCertificate({ url: certificateUrl(madeCertificate.token), number: String(madeCertificate.data.number ?? "") });
      })
      .catch(() => undefined);
    return () => {
      alive = false;
    };
  }, [job.id]);

  if (!linksAvailable()) return null;

  const makeReport = async () => {
    setBusy("report");
    setError("");
    try {
      const made = await publishReport(job.id);
      setReport(reportUrl(made.token));
    } catch (failure) {
      setError(linkErrorText(failure));
    } finally {
      setBusy("");
    }
  };

  const makeCertificate = async () => {
    setBusy("certificate");
    setError("");
    try {
      const made = await publishCertificate(job.id, product, years);
      setCertificate({ url: certificateUrl(made.token), number: made.number });
    } catch (failure) {
      setError(linkErrorText(failure));
    } finally {
      setBusy("");
    }
  };

  const afterPhotos = job.photos.filter((photo) => photo.stage === "after").length;

  return (
    <BrandCard>
      <div className="flex flex-col gap-4">
        <SectionHeader title={L10n.t("Klientui", "For the client", "Клиенту")} />
        {error ? <p className="rounded-control bg-accent/10 px-3 py-2 text-[13px] text-accent">{error}</p> : null}

        <div className="flex flex-col gap-2">
          <div className="flex items-start gap-3">
            <span className="mt-0.5 flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-accent/12 text-accent">
              <Sparkles size={18} aria-hidden />
            </span>
            <div className="min-w-0 flex-1">
              <p className="text-[15px] font-semibold">{L10n.t("Foto ataskaita", "Photo report", "Фотоотчёт")}</p>
              <p className="text-[12px] text-ink-secondary">
                {afterPhotos
                  ? L10n.t("Puslapis su nuotraukomis prieš ir po, atliktais darbais ir atsiliepimo mygtuku.", "A page with before/after photos, the work done and a review button.", "Страница с фото до/после, списком работ и кнопкой отзыва.")
                  : L10n.t("Pridėkite nuotraukų „po“ — ataskaita atrodys geriausiai.", "Add “after” photos — the report looks best with them.", "Добавьте фото «после» — с ними отчёт смотрится лучше.")}
              </p>
            </div>
          </div>
          {report ? (
            <LinkActions url={report} phone={job.customerPhone} text={reportMessage(firstName(job.customerName), job.vehicle, report)} onRefresh={makeReport} refreshing={busy === "report"} />
          ) : (
            <SecondaryButton onClick={makeReport} disabled={busy !== ""}>
              {busy === "report" ? L10n.t("Ruošiama…", "Preparing…", "Готовим…") : L10n.t("Sukurti ataskaitą", "Create report", "Создать отчёт")}
            </SecondaryButton>
          )}
        </div>

        <div className="flex flex-col gap-2 border-t border-divider pt-4">
          <div className="flex items-start gap-3">
            <span className="mt-0.5 flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-accent/12 text-accent">
              <FileBadge2 size={18} aria-hidden />
            </span>
            <div className="min-w-0 flex-1">
              <p className="text-[15px] font-semibold">
                {L10n.t("Garantijos sertifikatas", "Warranty certificate", "Гарантийный сертификат")}
                {certificate?.number ? <span className="ml-2 font-mono text-[12px] text-ink-secondary">{certificate.number}</span> : null}
              </p>
              <p className="text-[12px] text-ink-secondary">{L10n.t("Su numeriu ir QR patikra, klientas atsisiunčia PDF.", "Numbered, verifiable by QR; the client downloads a PDF.", "С номером и QR-проверкой, клиент скачивает PDF.")}</p>
            </div>
          </div>
          <div className="grid grid-cols-[1fr_auto] gap-2">
            <select
              className="h-10 rounded-control border border-divider bg-elevated px-3 text-[13px] text-ink"
              value={product}
              onChange={(e) => {
                const next = e.target.value as WarrantyProduct;
                setProduct(next);
                setYears(warrantyProducts().find((p) => p.id === next)?.years ?? 1);
              }}
              aria-label={L10n.t("Produktas", "Product", "Продукт")}
            >
              {warrantyProducts().map((item) => (
                <option key={item.id} value={item.id}>
                  {item.title}
                </option>
              ))}
            </select>
            <select
              className="h-10 rounded-control border border-divider bg-elevated px-3 text-[13px] text-ink"
              value={years}
              onChange={(e) => setYears(Number(e.target.value))}
              aria-label={L10n.t("Garantija, metai", "Warranty, years", "Гарантия, лет")}
            >
              {[1, 2, 3, 4, 5, 7, 10].map((value) => (
                <option key={value} value={value}>
                  {L10n.t(`${value} m.`, `${value} yr`, `${value} г.`)}
                </option>
              ))}
            </select>
          </div>
          {certificate ? (
            <LinkActions
              url={certificate.url}
              phone={job.customerPhone}
              text={certificateMessage(firstName(job.customerName), job.vehicle, certificate.url)}
              onRefresh={makeCertificate}
              refreshing={busy === "certificate"}
              refreshLabel={L10n.t("Išduoti iš naujo su pasirinktu produktu ir terminu", "Re-issue with the chosen product and term", "Выдать заново с выбранным продуктом и сроком")}
            />
          ) : (
            <SecondaryButton onClick={makeCertificate} disabled={busy !== ""}>
              {busy === "certificate" ? L10n.t("Ruošiama…", "Preparing…", "Готовим…") : L10n.t("Išduoti sertifikatą", "Issue certificate", "Выдать сертификат")}
            </SecondaryButton>
          )}
        </div>
      </div>
    </BrandCard>
  );
}

function LinkActions({ url, phone, text, onRefresh, refreshing, refreshLabel }: { url: string; phone: string; text: string; onRefresh: () => void; refreshing: boolean; refreshLabel?: string }) {
  const [copied, setCopied] = useState(false);
  const number = internationalPhone(phone);
  const button = "flex h-10 items-center justify-center gap-1.5 rounded-control border border-divider bg-elevated px-3 text-[13px] font-semibold text-ink transition hover:bg-elevated/70";
  return (
    <div className="flex flex-col gap-2">
      <div className="grid grid-cols-3 gap-2">
        {number ? (
          <a className={cn(button, "border-transparent bg-[#25D366] text-white hover:bg-[#25D366]/90")} href={`https://wa.me/${number.replace(/\D/g, "")}?text=${encodeURIComponent(text)}`} target="_blank" rel="noreferrer">
            <MessageCircle size={15} aria-hidden /> WhatsApp
          </a>
        ) : (
          <span />
        )}
        <button
          type="button"
          className={button}
          onClick={() => {
            void navigator.clipboard?.writeText(text);
            setCopied(true);
            setTimeout(() => setCopied(false), 1800);
          }}
        >
          {copied ? <Check size={15} aria-hidden /> : <Copy size={15} aria-hidden />}
          {copied ? L10n.t("Nukopijuota", "Copied", "Скопировано") : L10n.t("Kopijuoti", "Copy", "Копировать")}
        </button>
        <a className={button} href={url} target="_blank" rel="noreferrer">
          <ExternalLink size={15} aria-hidden /> {L10n.t("Atidaryti", "Open", "Открыть")}
        </a>
      </div>
      <button type="button" onClick={onRefresh} disabled={refreshing} className="self-start text-[12px] text-ink-tertiary hover:text-ink">
        {refreshing ? L10n.t("Atnaujinama…", "Updating…", "Обновляем…") : refreshLabel ?? L10n.t("Atnaujinti su naujausiomis nuotraukomis", "Update with the latest photos", "Обновить с последними фото")}
      </button>
    </div>
  );
}
