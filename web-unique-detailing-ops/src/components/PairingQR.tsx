import QRCode from "qrcode";
import { useEffect, useState } from "react";

/** The pairing code as a QR code, for the new phone's camera. */
export function PairingQR({ text, size = 240 }: { text: string; size?: number }) {
  const [src, setSrc] = useState<string | null>(null);

  useEffect(() => {
    let alive = true;
    QRCode.toDataURL(text, { errorCorrectionLevel: "M", margin: 2, width: size * 2, color: { dark: "#000000", light: "#ffffff" } })
      .then((url) => alive && setSrc(url))
      .catch(() => alive && setSrc(null));
    return () => {
      alive = false;
    };
  }, [text, size]);

  if (!src) return null;
  return (
    <div className="flex justify-center">
      <img
        src={src}
        width={size}
        height={size}
        alt="QR"
        className="rounded-control bg-white p-2"
        style={{ width: size, height: size, imageRendering: "pixelated" }}
      />
    </div>
  );
}
