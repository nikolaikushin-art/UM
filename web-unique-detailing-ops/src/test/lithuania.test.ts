import { describe, expect, it } from "vitest";

import { L10n } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { seedServices } from "@/lib/seed";

const nbsp = " ";

describe("money in euro cents", () => {
  it("formats the Lithuanian way", () => {
    expect(fmt.money(34_000)).toBe(`340${nbsp}€`);
    expect(fmt.money(1_250)).toBe(`12,50${nbsp}€`);
    expect(fmt.money(123_456_700)).toBe(`1${nbsp}234${nbsp}567${nbsp}€`);
  });

  it("parses what people type", () => {
    expect(fmt.parseMoney("12,50")).toBe(1_250);
    expect(fmt.parseMoney("12.5")).toBe(1_250);
    expect(fmt.parseMoney("1 240 €")).toBe(124_000);
    expect(fmt.parseMoney("")).toBeNull();
    expect(fmt.moneyInput(1_250)).toBe("12,50");
    expect(fmt.moneyExport(-2_000)).toBe("-20.00");
  });

  it("computes VAT contained in a VAT-inclusive price", () => {
    expect(fmt.vatIncluded(12_100)).toBe(2_100);
  });
});

describe("Lithuanian phone numbers", () => {
  it("normalises local formats to E.164", () => {
    expect(fmt.normalizePhone("+370 612 34567")).toBe("+37061234567");
    expect(fmt.normalizePhone("8 612 34567")).toBe("+37061234567");
    expect(fmt.normalizePhone("612 34567")).toBe("+37061234567");
    expect(fmt.normalizePhone("+371 2123 4567")).toBe("+37121234567");
  });
});

describe("three interface languages", () => {
  it("defaults to Lithuanian and switches on demand", () => {
    expect(L10n.language).toBe("lt");
    expect(L10n.t("Užsakymai", "Orders", "Заказы")).toBe("Užsakymai");
    L10n.setLanguage("en");
    expect(L10n.t("Užsakymai", "Orders", "Заказы")).toBe("Orders");
    L10n.setLanguage("ru");
    expect(L10n.t("Užsakymai", "Orders", "Заказы")).toBe("Заказы");
    L10n.setLanguage("lt");
  });
});

describe("Unique Motorworks price list", () => {
  it("ships the studio's services in euro cents", () => {
    const names = seedServices.map((service) => service.name);
    expect(names).toContain("Apsauginės PPF plėvelės klijavimas");
    expect(names).toContain("Keramikinių NANO dangų dengimas");
    // Every service on uniquemotorworks.lt is in the list.
    for (const name of [
      "Automobilių kėbulo poliravimas",
      "Automobilių spalvos keitimas",
      "Detalus automobilio plovimas",
      "Salono cheminis / sausas valymas",
      "Automobilių salono ozonavimas",
      "Ratlankių restauravimas",
      "Automobilių salono restauravimas",
    ]) {
      expect(names).toContain(name);
    }
    // Winter specials, exactly as published.
    const price = (name: string) => seedServices.find((service) => service.name === name)?.price;
    expect(price("Detalus automobilio valymas")).toBe(11_000);
    expect(price("Apsauginės kėbulo dangos padengimas")).toBe(25_000);
    expect(price("Cheminis salono valymas")).toBe(17_000);
    // Homepage autumn/winter offers are "+ PVM": stored VAT-inclusive, net shown as on the site.
    expect(price("Žibintų priežiūra")).toBe(18_150);
    expect(price("Kėbulo priežiūra")).toBe(41_140);
    expect(price("Kėbulo priežiūra TOP")).toBe(48_400);
    expect(price("Interjero priežiūra TOP")).toBe(21_780);
    expect(fmt.netPriceLabel(18_150)).toBe("150\u00A0€ + PVM");
    expect(fmt.netPriceLabel(41_140)).toBe("340\u00A0€ + PVM");
    expect(fmt.netPriceLabel(48_400)).toBe("400\u00A0€ + PVM");
    expect(fmt.netPriceLabel(21_780)).toBe("180\u00A0€ + PVM");
    expect(seedServices.length).toBe(17);
    // Integer cents; 0 means "price on request", never a negative or fractional amount.
    expect(seedServices.every((service) => Number.isInteger(service.price) && service.price >= 0)).toBe(true);
    // Stable ids, identical on iOS, Android and web, so sync never duplicates the list.
    expect(new Set(seedServices.map((service) => service.id)).size).toBe(seedServices.length);
    expect(seedServices.every((service) => /^5e100000-0000-0000-0000-0000000000\d{2}$/.test(service.id))).toBe(true);
  });
});

describe("technicians never see money", () => {
  it("hides euro amounts in history lines", () => {
    expect(fmt.hideMoney("Likutis 70\u00A0€ neapmokėtas")).toBe("Likutis ••• neapmokėtas");
    expect(fmt.hideMoney("Mokėjimas 1\u00A0499,99\u00A0€")).toBe("Mokėjimas •••");
    expect(fmt.hideMoney("Boksas 2")).toBe("Boksas 2");
  });
});
