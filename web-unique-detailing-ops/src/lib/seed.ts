import {
  type ChecklistStep,
  type Customer,
  type InventoryItem,
  type Job,
  type JobEvent,
  type Lead,
  type Payment,
  type ShiftRecord,
  type StaffMember,
  type Vehicle,
  uuid,
} from "./domain";
import { seedServices } from "./priceList";

export { seedServices };

/**
 * Demo dataset used on first launch. Once anything is edited the state is
 * persisted locally and the seed is no longer applied. A production build never
 * loads it — a real studio must not find invented clients in its books.
 */

/** Fixed identifiers so orders, payments and clients link up across collections. */
const fixedID = (prefix: string, n: number): string =>
  // Lower-case, like every UUID on the wire, so synced devices agree on IDs.
  `${prefix}0000-0000-0000-0000-${`${n}`.padStart(12, "0")}`.toLowerCase();

export const seedTime = (hour: number, minute: number, dayOffset = 0): string => {
  const date = new Date();
  date.setHours(0, 0, 0, 0);
  date.setDate(date.getDate() + dayOffset);
  date.setHours(hour, minute, 0, 0);
  return date.toISOString();
};

const steps = (
  titles: string[],
  options: { doneCount?: number; runningIndex?: number; minutes?: number[] } = {},
): ChecklistStep[] => {
  const { doneCount = 0, runningIndex, minutes = [] } = options;
  return titles.map((title, index) => ({
    id: uuid(),
    title,
    isDone: index < doneCount,
    elapsedSeconds: index < minutes.length ? minutes[index] * 60 : 0,
    startedAt:
      runningIndex === index ? new Date(Date.now() - 360_000).toISOString() : null,
  }));
};

const customer = (
  n: number,
  fullName: string,
  phone: string,
  extra: { email?: string; note?: string; dayOffset?: number; hour?: number } = {},
): Customer => ({
  id: fixedID("C100", n),
  fullName,
  phone,
  email: extra.email ?? "",
  note: extra.note ?? "",
  createdAt: seedTime(extra.hour ?? 10, 0, extra.dayOffset ?? -60),
});

/* -------------------------------------------------------------------------- */
/* Staff — the demo directory                                                 */
/* -------------------------------------------------------------------------- */

export const demoStaff: StaffMember[] = [
  {
    id: fixedID("5100", 1),
    fullName: "Mantas Jonaitis",
    email: "mantas@uniquemotorworks.lt",
    role: "manager",
    initials: "MJ",
    dailyTarget: 6,
    isActive: true,
    createdAt: seedTime(9, 0, -400),
  },
  {
    id: fixedID("5100", 2),
    fullName: "Rūta Petrauskienė",
    email: "ruta@uniquemotorworks.lt",
    role: "reception",
    initials: "RP",
    dailyTarget: 6,
    isActive: true,
    createdAt: seedTime(9, 0, -380),
  },
  {
    id: fixedID("5100", 3),
    fullName: "Tomas Kazlauskas",
    email: "tomas@uniquemotorworks.lt",
    role: "master",
    initials: "TK",
    dailyTarget: 6,
    isActive: true,
    createdAt: seedTime(9, 0, -350),
  },
  {
    id: fixedID("5100", 4),
    fullName: "Eglė Vaitkutė",
    email: "egle@uniquemotorworks.lt",
    role: "master",
    initials: "EV",
    dailyTarget: 6,
    isActive: true,
    createdAt: seedTime(9, 0, -300),
  },
  {
    id: fixedID("5100", 5),
    fullName: "Darius Stankevičius",
    email: "darius@uniquemotorworks.lt",
    role: "master",
    initials: "DS",
    dailyTarget: 6,
    isActive: true,
    createdAt: seedTime(9, 0, -200),
  },
];

/** Demo accounts get this password, so the verification path matches production. */
export const DEMO_PASSWORD = "unique2026";

/* -------------------------------------------------------------------------- */
/* Clients & vehicles                                                         */
/* -------------------------------------------------------------------------- */

export const petrov = customer(1, "Jonas Petraitis", "+370 621 24011", {
  email: "jonas.petraitis@gmail.com",
  note: "Nuolatinis klientas, mieliau skambina.",
  dayOffset: -210,
});
export const smirnova = customer(2, "Agnė Kazlauskienė", "+370 621 11842", {
  email: "agne.kazlauskiene@gmail.com",
  dayOffset: -140,
  hour: 11,
});
export const orlov = customer(3, "Lukas Jankauskas", "+370 681 77163", {
  dayOffset: -96,
  hour: 12,
});
export const kuznetsova = customer(4, "Ieva Paulauskienė", "+370 611 30477", {
  dayOffset: -60,
  hour: 9,
});
export const romanov = customer(5, "Paulius Žukauskas", "+370 621 22090", {
  note: "Keramika kartą per metus, priminti vasarį.",
  dayOffset: -380,
  hour: 16,
});
export const kirillov = customer(6, "Mindaugas Butkus", "+370 603 55508", {
  dayOffset: -45,
  hour: 13,
});
export const belova = customer(7, "Greta Urbonaitė", "+370 621 44119", {
  dayOffset: -30,
  hour: 9,
});
export const litvinova = customer(8, "Laura Vasiliauskaitė", "+370 696 70031", {
  email: "laura.v@inbox.lt",
  dayOffset: -12,
  hour: 14,
});
export const ershov = customer(9, "Karolis Navickas", "+370 600 81223", {
  dayOffset: -5,
  hour: 15,
});

export const seedCustomers: Customer[] = [
  petrov,
  smirnova,
  orlov,
  kuznetsova,
  romanov,
  kirillov,
  belova,
  litvinova,
  ershov,
];

const vehicle = (
  n: number,
  customerID: string,
  model: string,
  plate: string,
  year: string,
  color: string,
  assetName: string,
): Vehicle => ({
  id: fixedID("A100", n),
  customerID,
  model,
  plate,
  year,
  color,
  assetName,
});

export const seedVehicles: Vehicle[] = [
  vehicle(1, petrov.id, "BMW X5", "KLM 123", "2021", "Juoda", "bmw"),
  vehicle(2, smirnova.id, "Mercedes C-Class", "EVA 777", "2019", "Sidabrinė", "mercedes"),
  vehicle(3, orlov.id, "Audi Q7", "JNK 500", "2020", "Mėlyna", "audi"),
  vehicle(4, kuznetsova.id, "Toyota Camry", "MTR 789", "2022", "Balta", "toyota"),
  vehicle(5, romanov.id, "Porsche Cayenne", "UMW 300", "2023", "Grafitinė", "porsche"),
  vehicle(6, kirillov.id, "Mercedes-Benz GLE", "KRP 440", "2020", "Tamsiai pilka", "mercedes"),
  vehicle(7, belova.id, "Porsche Macan", "HEV 808", "2021", "Juoda", "porsche"),
  vehicle(8, litvinova.id, "Toyota RAV4", "LAS 119", "2024", "Balta", "toyota"),
  vehicle(9, ershov.id, "Audi A6", "ROT 202", "2022", "Pilka", "audi"),
];

/* -------------------------------------------------------------------------- */
/* Price list — ships in every build, not demo data                           */
/* -------------------------------------------------------------------------- */

/** The studio's price list, as published on uniquemotorworks.lt. 0 = price agreed per car. */

/* -------------------------------------------------------------------------- */
/* Leads                                                                      */
/* -------------------------------------------------------------------------- */

export const seedLeads: Lead[] = [
  {
    id: fixedID("11ad", 1),
    fullName: "Vytautas Kairys",
    phone: "+370 621 55501",
    vehicleModel: "Porsche Macan",
    serviceName: "Keramikinių NANO dangų dengimas",
    source: "instagram",
    callbackAt: seedTime(14, 0),
    note: "Klausė apie dangos garantiją.",
    createdAt: seedTime(9, 15),
    isConverted: false,
    convertedJobID: null,
  },
  {
    id: fixedID("11ad", 2),
    fullName: "Simona Balčiūnaitė",
    phone: "+370 621 33384",
    vehicleModel: "Kia Sportage",
    serviceName: "Automobilių kėbulo poliravimas",
    source: "site",
    callbackAt: seedTime(18, 30, 1),
    note: "",
    createdAt: seedTime(10, 5),
    isConverted: false,
    convertedJobID: null,
  },
  {
    id: fixedID("11ad", 3),
    fullName: "Andrius Rimkus",
    phone: "+370 611 90255",
    vehicleModel: "Volkswagen Tiguan",
    serviceName: "Cheminis salono valymas",
    source: "referral",
    callbackAt: null,
    note: "Rekomendavo Karolis Navickas.",
    createdAt: seedTime(11, 40),
    isConverted: false,
    convertedJobID: null,
  },
];

/* -------------------------------------------------------------------------- */
/* Warehouse                                                                  */
/* -------------------------------------------------------------------------- */

const item = (
  n: number,
  name: string,
  subtitle: string,
  category: InventoryItem["category"],
  unit: string,
  quantity: number,
  capacity: number,
  lowThreshold: number,
  pricePerUnit: number,
): InventoryItem => ({
  id: fixedID("17E0", n),
  name,
  subtitle,
  category,
  unit,
  quantity,
  capacity,
  lowThreshold,
  pricePerUnit,
  photo: null,
});

export const seedInventory: InventoryItem[] = [
  item(1, "Vaškas Carbon Wax", "Apsauginis vaškas, premium", "chemicals", "l", 1.2, 2, 0.5, 4_500),
  item(2, "Poliravimo pasta 3M", "Abrazyvinė pasta", "polish", "ml", 400, 2000, 500, 3),
  item(3, "Mikropluošto šluostės", "Premium, 400 g/m²", "consumables", "vnt.", 60, 80, 20, 250),
  item(4, "Kėbulo šampūnas", "pH neutralus", "chemicals", "l", 3.5, 5, 1, 1_200),
  item(5, "Poliravimo padai", "Įvairaus kietumo", "equipment", "vnt.", 8, 40, 10, 900),
  item(6, "Salono valiklis", "Audiniams ir plastikui", "chemicals", "l", 2.4, 4, 1, 1_100),
  item(7, "Keramika Ceramic Pro", "9H apsauginė danga", "chemicals", "ml", 120, 600, 150, 120),
  item(8, "Nuriebalintojas", "Izopropilo pagrindu", "chemicals", "l", 4, 5, 1, 800),
  item(9, "Aplikatoriai", "Poroloniniai, vidutiniai", "consumables", "vnt.", 45, 100, 20, 150),
  item(10, "Abrazyvinis molis", "Lako valymui", "consumables", "vnt.", 6, 20, 8, 1_500),
];

/* -------------------------------------------------------------------------- */
/* Orders                                                                     */
/* -------------------------------------------------------------------------- */

export const jobID = (n: number): string => fixedID("E100", n);

const event = (date: string, title: string, detail: string, actor: string): JobEvent => ({
  id: uuid(),
  date,
  title,
  detail,
  actor,
});

export const seedJobs = (inventory: InventoryItem[]): Job[] => {
  const itemID = (name: string): string =>
    inventory.find((entry) => entry.name === name)?.id ?? uuid();
  const vehicleID = (model: string): string =>
    seedVehicles.find((entry) => entry.model === model)?.id ?? uuid();

  const base = (
    n: number,
    fields: Partial<Job> & {
      vehicle: string;
      plate: string;
      customerName: string;
      customerPhone: string;
      service: string;
      bay: number;
      start: string;
      end: string;
      price: number;
      status: Job["status"];
      assetName: string;
      assignedTo: string;
      steps: ChecklistStep[];
    },
  ): Job => ({
    id: jobID(n),
    materials: [],
    photos: [],
    notes: "",
    completedAt: null,
    clientID: null,
    vehicleID: null,
    discount: 0,
    checkIn: null,
    handover: null,
    invoice: null,
    history: [],
    ...fields,
  });

  const lexus = base(6, {
    vehicle: "Mercedes-Benz GLE",
    plate: "KRP 440",
    customerName: "Mindaugas Butkus",
    customerPhone: kirillov.phone,
    service: "Žibintų priežiūra",
    bay: 2,
    start: seedTime(13, 0),
    end: seedTime(14, 15),
    price: 15_000,
    status: "done",
    assetName: "mercedes",
    assignedTo: "Eglė Vaitkutė",
    steps: steps(["Maskavimas", "Šlifavimas", "Poliravimas", "Apsauginis lakas"], {
      doneCount: 4,
      minutes: [8, 22, 18, 10],
    }),
    clientID: kirillov.id,
    vehicleID: vehicleID("Mercedes-Benz GLE"),
    completedAt: seedTime(14, 10),
    checkIn: {
      mileage: 64_300,
      damageNotes: "",
      signature: null,
      checkedAt: seedTime(12, 50),
      receivedBy: "Rūta Petrauskienė",
    },
    handover: {
      inspectionDone: true,
      handedAt: seedTime(14, 10),
      receivedBy: "Rūta Petrauskienė",
    },
    invoice: { number: 4098, issuedAt: seedTime(14, 12), sentTo: kirillov.phone },
    history: [
      event(seedTime(9, 10), "Užsakymas sukurtas", "Žibintų priežiūra, boksas 2", "Rūta Petrauskienė"),
      event(seedTime(12, 50), "Automobilis priimtas", "Rida 64 300 km", "Rūta Petrauskienė"),
      event(seedTime(14, 10), "Automobilis atiduotas", "Apmokėta pilnai", "Rūta Petrauskienė"),
    ],
  });

  const rover = base(7, {
    vehicle: "Porsche Macan",
    plate: "HEV 808",
    customerName: "Greta Urbonaitė",
    customerPhone: belova.phone,
    service: "Detalus automobilio plovimas",
    bay: 1,
    start: seedTime(9, 0),
    end: seedTime(10, 30),
    price: 7_000,
    status: "done",
    assetName: "porsche",
    assignedTo: "Tomas Kazlauskas",
    steps: steps(["Kėbulo plovimas", "Džiovinimas", "Ratlankių valymas", "Galutinė apžiūra"], {
      doneCount: 4,
      minutes: [14, 9, 16, 6],
    }),
    clientID: belova.id,
    vehicleID: vehicleID("Porsche Macan"),
    completedAt: seedTime(10, 25),
    checkIn: {
      mileage: 31_700,
      damageNotes: "Skilimas ant vairuotojo durelių",
      signature: null,
      checkedAt: seedTime(8, 55),
      receivedBy: "Rūta Petrauskienė",
    },
    handover: {
      inspectionDone: true,
      handedAt: seedTime(10, 25),
      receivedBy: "Rūta Petrauskienė",
    },
    history: [
      event(seedTime(8, 40), "Užsakymas sukurtas", "Detalus automobilio plovimas, boksas 1", "Rūta Petrauskienė"),
      event(seedTime(8, 55), "Automobilis priimtas", "Rida 31 700 km · skilimas ant durelių", "Rūta Petrauskienė"),
      event(seedTime(10, 25), "Automobilis atiduotas", "Likutis 70 € neapmokėtas", "Rūta Petrauskienė"),
    ],
  });

  const bmw = base(1, {
    vehicle: "BMW X5",
    plate: "KLM 123",
    customerName: "Jonas Petraitis",
    customerPhone: petrov.phone,
    service: "Detalus automobilio valymas",
    bay: 2,
    start: seedTime(9, 30),
    end: seedTime(12, 0),
    price: 9_000,
    status: "inProgress",
    assetName: "bmw",
    assignedTo: "Tomas Kazlauskas",
    steps: steps(
      ["Kėbulo plovimas", "Cheminis salono valymas", "Poliravimas", "Ilgalaikio vaško dengimas", "Galutinė apžiūra"],
      { doneCount: 2, runningIndex: 2, minutes: [12, 25] },
    ),
    materials: [
      { id: uuid(), itemID: itemID("Vaškas Carbon Wax"), name: "Vaškas Carbon Wax", quantity: 200, unit: "ml" },
      { id: uuid(), itemID: itemID("Poliravimo pasta 3M"), name: "Poliravimo pasta 3M", quantity: 150, unit: "ml" },
      { id: uuid(), itemID: itemID("Mikropluošto šluostės"), name: "Mikropluošto šluostės", quantity: 4, unit: "vnt." },
    ],
    notes: "Klientas prašė ypatingą dėmesį skirti ratlankiams. Naudoti apsauginę dangą.",
    clientID: petrov.id,
    vehicleID: vehicleID("BMW X5"),
    checkIn: {
      mileage: 45_900,
      damageNotes: "",
      signature: null,
      checkedAt: seedTime(9, 20),
      receivedBy: "Rūta Petrauskienė",
    },
    history: [
      event(seedTime(8, 30), "Užsakymas sukurtas", "Detalus automobilio valymas, boksas 2", "Rūta Petrauskienė"),
      event(seedTime(9, 20), "Automobilis priimtas", "Rida 45 900 km", "Rūta Petrauskienė"),
      event(seedTime(9, 25), "Mokėjimas 50 €", "Avansas · grynieji", "Rūta Petrauskienė"),
    ],
  });

  const mercedes = base(2, {
    vehicle: "Mercedes C-Class",
    plate: "EVA 777",
    customerName: "Agnė Kazlauskienė",
    customerPhone: smirnova.phone,
    service: "Automobilių kėbulo poliravimas",
    bay: 1,
    start: seedTime(11, 0),
    end: seedTime(12, 30),
    price: 34_000,
    status: "checkedIn",
    assetName: "mercedes",
    assignedTo: "Eglė Vaitkutė",
    steps: steps([
      "Kėbulo paruošimas",
      "Abrazyvinis poliravimas",
      "Apsauginė priemonė",
      "Kokybės kontrolė",
    ]),
    clientID: smirnova.id,
    vehicleID: vehicleID("Mercedes C-Class"),
    checkIn: {
      mileage: 58_200,
      damageNotes: "Smulkūs įbrėžimai ant variklio dangčio",
      signature: null,
      checkedAt: seedTime(10, 40),
      receivedBy: "Rūta Petrauskienė",
    },
    history: [
      event(seedTime(10, 0), "Užsakymas sukurtas", "Automobilių kėbulo poliravimas, boksas 1", "Rūta Petrauskienė"),
      event(seedTime(10, 40), "Automobilis priimtas", "Rida 58 200 km · įbrėžimai ant dangčio", "Rūta Petrauskienė"),
    ],
  });

  const audi = base(3, {
    vehicle: "Audi Q7",
    plate: "JNK 500",
    customerName: "Lukas Jankauskas",
    customerPhone: orlov.phone,
    service: "Cheminis salono valymas",
    bay: 3,
    start: seedTime(13, 15),
    end: seedTime(15, 0),
    price: 18_000,
    status: "scheduled",
    assetName: "audi",
    assignedTo: "Darius Stankevičius",
    steps: steps([
      "Salono siurbimas",
      "Lubų valymas",
      "Sėdynių valymas",
      "Plastiko valymas",
      "Odos impregnavimas",
      "Galutinė apžiūra",
    ]),
    clientID: orlov.id,
    vehicleID: vehicleID("Audi Q7"),
  });

  const toyota = base(4, {
    vehicle: "Toyota Camry",
    plate: "MTR 789",
    customerName: "Ieva Paulauskienė",
    customerPhone: kuznetsova.phone,
    service: "Automobilių salono ozonavimas",
    bay: 1,
    start: seedTime(15, 30),
    end: seedTime(17, 0),
    price: 4_500,
    status: "scheduled",
    assetName: "toyota",
    assignedTo: "Tomas Kazlauskas",
    steps: steps([
      "Kėbulo plovimas",
      "Džiovinimas",
      "Stiklų apdorojimas",
      "Žibintų priežiūra",
      "Galutinė apžiūra",
    ]),
    clientID: kuznetsova.id,
    vehicleID: vehicleID("Toyota Camry"),
  });

  const porsche = base(5, {
    vehicle: "Porsche Cayenne",
    plate: "UMW 300",
    customerName: "Paulius Žukauskas",
    customerPhone: romanov.phone,
    service: "Keramikinių NANO dangų dengimas",
    bay: 3,
    start: seedTime(16, 0),
    end: seedTime(18, 30),
    price: 55_000,
    status: "scheduled",
    assetName: "porsche",
    assignedTo: "Darius Stankevičius",
    steps: steps([
      "Plovimas ir nuriebalinimas",
      "Abrazyvinis poliravimas",
      "Keramikos dengimas",
      "Polimerizacija",
      "Kokybės kontrolė",
    ]),
    clientID: romanov.id,
    vehicleID: vehicleID("Porsche Cayenne"),
  });

  const tesla = base(8, {
    vehicle: "Toyota RAV4",
    plate: "LAS 119",
    customerName: "Laura Vasiliauskaitė",
    customerPhone: litvinova.phone,
    service: "Apsauginės PPF plėvelės klijavimas",
    bay: 2,
    start: seedTime(10, 0, 1),
    end: seedTime(13, 0, 1),
    price: 180_000,
    status: "scheduled",
    assetName: "toyota",
    assignedTo: "Darius Stankevičius",
    steps: steps([
      "Kėbulo paruošimas",
      "Plėvelės iškirpimas",
      "Klijavimas",
      "Kaitinimas ir sutraukimas",
      "Kokybės kontrolė",
    ]),
    clientID: litvinova.id,
    vehicleID: vehicleID("Toyota RAV4"),
  });

  const volvo = base(9, {
    vehicle: "Audi A6",
    plate: "ROT 202",
    customerName: "Karolis Navickas",
    customerPhone: ershov.phone,
    service: "Cheminis salono valymas",
    bay: 3,
    start: seedTime(14, 0, 1),
    end: seedTime(16, 30, 1),
    price: 19_000,
    status: "scheduled",
    assetName: "audi",
    assignedTo: "Eglė Vaitkutė",
    steps: steps(["Salono siurbimas", "Sėdynių valymas", "Plastiko valymas", "Galutinė apžiūra"]),
    clientID: ershov.id,
    vehicleID: vehicleID("Audi A6"),
  });

  return [bmw, mercedes, audi, toyota, porsche, lexus, rover, tesla, volvo];
};

export const seedPayments: Payment[] = [
  {
    id: fixedID("9A10", 1),
    jobID: jobID(6),
    amount: 15_000,
    method: "card",
    note: "Pilnas apmokėjimas atidavimo metu",
    date: seedTime(14, 12),
    receivedBy: "Rūta Petrauskienė",
    status: "paid",
    externalID: "",
    provider: "cashdesk",
    idempotencyKey: "",
    refundOf: null,
  },
  {
    id: fixedID("9A10", 2),
    jobID: jobID(1),
    amount: 5_000,
    method: "cash",
    note: "Avansas",
    date: seedTime(9, 25),
    receivedBy: "Rūta Petrauskienė",
    status: "paid",
    externalID: "",
    provider: "cashdesk",
    idempotencyKey: "",
    refundOf: null,
  },
];

export const seedShifts = (staff: StaffMember[]): ShiftRecord[] => {
  const byName = (name: string): StaffMember | undefined =>
    staff.find((member) => member.fullName === name);
  const records: ShiftRecord[] = [];

  // Yesterday, for the week totals.
  const anna = byName("Eglė Vaitkutė");
  if (anna) {
    records.push({
      id: uuid(),
      staffID: anna.id,
      start: seedTime(9, 0, -1),
      end: seedTime(19, 0, -1),
    });
  }
  const sergey = byName("Tomas Kazlauskas");
  if (sergey) {
    records.push({
      id: uuid(),
      staffID: sergey.id,
      start: seedTime(9, 0, -1),
      end: seedTime(21, 0, -1),
    });
  }

  // Today: everyone already clocked in, masters mid-shift.
  for (const name of ["Tomas Kazlauskas", "Eglė Vaitkutė", "Darius Stankevičius", "Rūta Petrauskienė"]) {
    const person = byName(name);
    if (person) {
      records.push({ id: uuid(), staffID: person.id, start: seedTime(9, 0), end: null });
    }
  }
  const igor = byName("Mantas Jonaitis");
  if (igor) {
    records.push({ id: uuid(), staffID: igor.id, start: seedTime(9, 30), end: null });
  }
  return records;
};

export const seedNotifications = () => [
  {
    id: uuid(),
    kind: "inventory" as const,
    title: "Medžiaga baigiasi",
    message: "Poliravimo pasta 3M — liko 400 ml iš 2000 ml.",
    date: seedTime(8, 45),
    isRead: false,
  },
  {
    id: uuid(),
    kind: "orders" as const,
    title: "Nauja rezervacija",
    message: "Porsche Cayenne — keramikinių NANO dangų dengimas, boksas 3, 16:00.",
    date: seedTime(9, 5),
    isRead: false,
  },
  {
    id: uuid(),
    kind: "money" as const,
    title: "Užsakymas neapmokėtas",
    message: "Porsche Macan — likutis 70 € po atidavimo.",
    date: seedTime(10, 30),
    isRead: false,
  },
];
