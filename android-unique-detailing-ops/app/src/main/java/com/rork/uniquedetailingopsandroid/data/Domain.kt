package com.rork.uniquedetailingopsandroid.data

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.util.UUID
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Domain model for Unique Detailing Ops, ported 1:1 from the Swift sources.
 *
 * The studio runs through one object — the Order (`Job`). Client, vehicle,
 * service, bay, master, steps, materials, photos, check-in, handover, payments
 * and the invoice all hang off it; nothing lives in a separate module.
 */

fun newId(): String = UUID.randomUUID().toString()

/* -------------------------------------------------------------------------- */
/* Localization                                                               */
/* -------------------------------------------------------------------------- */

@Serializable
enum class AppLanguage {
    @SerialName("lt") LT,
    @SerialName("en") EN,
    @SerialName("ru") RU;

    /** Each language names itself, so anyone can find their own. */
    val title: String
        get() = when (this) {
            LT -> "Lietuvių"
            EN -> "English"
            RU -> "Русский"
        }

    val code: String get() = name

    /** BCP-47 tag used for formatting dates and numbers. */
    val localeTag: String
        get() = when (this) {
            LT -> "lt-LT"
            EN -> "en-IE"
            RU -> "ru-RU"
        }
}

/**
 * Business logic never embeds a display string directly — it calls
 * `L10n.t(lt, en, ru)`, so every string ships in all three languages side by
 * side. The same strings, word for word, are used by the iOS and desktop apps
 * (see `shared/i18n/catalog.json`). Lithuanian is the default.
 */
object L10n {
    @Volatile
    var language: AppLanguage = AppLanguage.LT

    fun t(lt: String, en: String, ru: String): String = when (language) {
        AppLanguage.LT -> lt
        AppLanguage.EN -> en
        AppLanguage.RU -> ru
    }

    val locale: java.util.Locale get() = java.util.Locale.forLanguageTag(language.localeTag)
}

/**
 * A translatable label stored in a constant (enum entries, static tables).
 * Unlike a plain `L10n.t(...)` call it resolves on every read, so switching
 * the language updates these labels too.
 */
class Tr(private val lt: String, private val en: String, private val ru: String) {
    val value: String get() = L10n.t(lt, en, ru)
    override fun toString(): String = value
}

/* -------------------------------------------------------------------------- */
/* Roles & permissions                                                        */
/* -------------------------------------------------------------------------- */

@Serializable
enum class StaffRole {
    @SerialName("master") MASTER,
    @SerialName("reception") RECEPTION,
    @SerialName("manager") MANAGER;

    val title: String
        get() = when (this) {
            MASTER -> L10n.t("Meistras", "Technician", "Мастер")
            RECEPTION -> L10n.t("Administratorius", "Front desk", "Приёмка")
            MANAGER -> L10n.t("Vadovas", "Manager", "Руководитель")
        }

    val subtitle: String
        get() = when (this) {
            MASTER -> L10n.t("Darbai boksuose", "Work in the bays", "Работы в боксах")
            RECEPTION -> L10n.t("Rezervacijos, priėmimas, atidavimas, mokėjimai", "Bookings, check-in, handover, payments", "Запись, приёмка, выдача, оплаты")
            MANAGER -> L10n.t("Visa studija", "The whole studio", "Студия целиком")
        }

    /** Managers first in every list, then the front desk, then masters. */
    val sortOrder: Int
        get() = when (this) {
            MANAGER -> 0
            RECEPTION -> 1
            MASTER -> 2
        }

    /** Masters never see prices, revenue or client debts. */
    val canSeeMoney: Boolean get() = this != MASTER

    /** Only reception and the manager run the front desk. */
    val runsFrontDesk: Boolean get() = this != MASTER

    fun can(permission: Permission): Boolean = permissions.contains(permission)

    /** Least privilege: each role gets exactly what the job requires. */
    val permissions: Set<Permission>
        get() = when (this) {
            MASTER -> setOf(Permission.ORDERS_READ, Permission.INVENTORY_READ, Permission.TEAM_READ)
            RECEPTION -> setOf(
                Permission.ORDERS_READ, Permission.ORDERS_CREATE, Permission.ORDERS_CHECKIN,
                Permission.ORDERS_HANDOVER, Permission.CLIENTS_READ, Permission.CLIENTS_CREATE,
                Permission.CLIENTS_UPDATE, Permission.PAYMENTS_READ, Permission.PAYMENTS_CREATE,
                Permission.INVOICES_ISSUE, Permission.PRICES_READ, Permission.INVENTORY_READ,
                Permission.INVENTORY_MANAGE, Permission.TEAM_READ,
                // Reception receives the request, but a manager decides how it ends.
                Permission.DATAREQUESTS_MANAGE,
            )
            MANAGER -> Permission.entries.toSet()
        }
}

/**
 * Every sensitive capability is one permission. Screens ask
 * `store.can(Permission.PAYMENTS_REFUND)` instead of comparing roles inline, so
 * access rules live in exactly one place and can be mirrored by a server later.
 */
enum class Permission(private val tr: Tr) {
    ORDERS_READ(Tr("Užsakymų peržiūra", "View orders", "Просмотр заказов")),
    ORDERS_CREATE(Tr("Rezervacijų kūrimas", "Create bookings", "Создание записей")),
    ORDERS_CHECKIN(Tr("Automobilio priėmimas", "Car check-in", "Приёмка авто")),
    ORDERS_HANDOVER(Tr("Automobilio atidavimas", "Car handover", "Выдача авто")),
    ORDERS_REOPEN(Tr("Grąžinimas į darbą", "Reopen work", "Возврат в работу")),
    ORDERS_DELETE(Tr("Užsakymų šalinimas", "Delete orders", "Удаление заказов")),
    CLIENTS_READ(Tr("Klientų peržiūra", "View clients", "Просмотр клиентов")),
    CLIENTS_CREATE(Tr("Klientų pridėjimas", "Add clients", "Добавление клиентов")),
    CLIENTS_UPDATE(Tr("Klientų redagavimas", "Edit clients", "Изменение клиентов")),
    PAYMENTS_READ(Tr("Mokėjimų peržiūra", "View payments", "Просмотр оплат")),
    PAYMENTS_CREATE(Tr("Mokėjimų priėmimas", "Take payments", "Приём оплат")),
    PAYMENTS_REFUND(Tr("Mokėjimų grąžinimas", "Refund payments", "Возврат оплат")),
    INVOICES_ISSUE(Tr("Sąskaitų išrašymas", "Issue invoices", "Выставление счетов")),
    PRICES_READ(Tr("Kainoraščio peržiūra", "View price list", "Просмотр прайса")),
    PRICES_EDIT(Tr("Kainų keitimas", "Change prices", "Изменение цен")),
    INVENTORY_READ(Tr("Sandėlio peržiūra", "View inventory", "Просмотр склада")),
    INVENTORY_MANAGE(Tr("Sandėlio valdymas", "Manage inventory", "Управление складом")),
    TEAM_READ(Tr("Komandos peržiūra", "View team", "Просмотр команды")),
    REPORTS_READ(Tr("Ataskaitos", "Reports", "Отчёты")),
    AUDIT_READ(Tr("Veiksmų žurnalas", "Audit journal", "Журнал действий")),
    DATA_EXPORT(Tr("Duomenų eksportas", "Data exported", "Выгрузка данных")),
    DATA_PURGE(Tr("Duomenų bazės išvalymas", "Database purge", "Очистка базы")),
    COMPLIANCE_READ(Tr("Atitikties skydelis", "Compliance panel", "Панель соответствия")),
    DATAREQUESTS_MANAGE(Tr("Duomenų subjektų prašymai", "Data subject requests", "Обращения субъектов данных")),
    STAFF_MANAGE(Tr("Darbuotojų valdymas", "Staff management", "Управление сотрудниками")),
    STRUCTURE_MANAGE(Tr("Zonų ir boksų valdymas", "Manage zones and bays", "Управление зонами и боксами")),
    OFFERS_MANAGE(Tr("Akcijų ir nuolaidų valdymas", "Manage offers and discounts", "Управление акциями и скидками"));

    val title: String get() = tr.value
}

/* -------------------------------------------------------------------------- */
/* Order lifecycle                                                            */
/* -------------------------------------------------------------------------- */

@Serializable
enum class JobStatus {
    @SerialName("scheduled") SCHEDULED,
    @SerialName("checkedIn") CHECKED_IN,
    @SerialName("pending") PENDING,
    @SerialName("inProgress") IN_PROGRESS,
    @SerialName("ready") READY,
    @SerialName("done") DONE;

    val title: String
        get() = when (this) {
            SCHEDULED -> L10n.t("Užregistruotas", "Booked", "Записан")
            CHECKED_IN -> L10n.t("Priimtas", "Checked in", "Принят")
            PENDING -> L10n.t("Laukia", "Waiting", "Ожидает")
            IN_PROGRESS -> L10n.t("Vykdoma", "In progress", "В работе")
            READY -> L10n.t("Paruoštas", "Ready", "Готова")
            DONE -> L10n.t("Atiduotas", "Handed over", "Выдан")
        }

    /** The car has been accepted into the studio — real work or wait. */
    val isInStudio: Boolean
        get() = this == CHECKED_IN || this == PENDING || this == IN_PROGRESS || this == READY
}

@Serializable
data class ChecklistStep(
    val id: String = newId(),
    val title: String,
    val isDone: Boolean = false,
    /** Accumulated work time in seconds, logged when the step is running. */
    val elapsedSeconds: Int = 0,
    /** Epoch millis set while the step is actively being worked on. */
    val startedAt: Long? = null,
) {
    val isRunning: Boolean get() = startedAt != null

    /** Total logged time including the currently running interval. */
    fun liveSeconds(now: Long = System.currentTimeMillis()): Int =
        startedAt?.let { elapsedSeconds + ((now - it) / 1000).toInt() } ?: elapsedSeconds
}

@Serializable
data class MaterialUse(
    val id: String = newId(),
    val itemID: String,
    val name: String,
    val quantity: Double,
    val unit: String,
)

@Serializable
enum class PhotoStage {
    @SerialName("before") BEFORE,
    @SerialName("after") AFTER;

    val title: String get() = if (this == BEFORE) L10n.t("Prieš darbus", "Before work", "До работ") else L10n.t("Po darbų", "After work", "После работ")
}

@Serializable
data class JobPhoto(
    val id: String = newId(),
    val stage: PhotoStage,
    /** File name inside the app's protected photos folder. */
    val fileName: String,
    val date: Long = System.currentTimeMillis(),
)

/**
 * Check-in performed when the car arrives: mileage and damages are noted, the
 * client signs the service confirmation with a finger.
 */
@Serializable
data class CheckInRecord(
    val mileage: Int = 0,
    val damageNotes: String = "",
    /** File name of the signature bitmap. */
    val signatureFile: String? = null,
    val checkedAt: Long = System.currentTimeMillis(),
    val receivedBy: String = "",
)

@Serializable
data class HandoverRecord(
    val inspectionDone: Boolean = true,
    val handedAt: Long = System.currentTimeMillis(),
    val receivedBy: String = "",
)

@Serializable
data class InvoiceRecord(
    val number: Int,
    val issuedAt: Long = System.currentTimeMillis(),
    val sentTo: String = "",
)

/** One line in the order's timeline. Settles every dispute. */
@Serializable
data class JobEvent(
    val id: String = newId(),
    val date: Long = System.currentTimeMillis(),
    val title: String,
    val detail: String = "",
    val actor: String = "",
)

@Serializable
data class Job(
    val id: String = newId(),
    val vehicle: String,
    val plate: String,
    val customerName: String,
    val customerPhone: String,
    val service: String,
    /** Legacy bay number (older app versions show it); `bayId` is authoritative. */
    val bay: Int,
    /** The bay, and through it the zone (see Zones.kt). */
    val bayId: String? = null,
    val start: Long,
    val end: Long,
    val price: Int,
    val status: JobStatus,
    val assetName: String = "",
    val assignedTo: String,
    val steps: List<ChecklistStep> = emptyList(),
    val materials: List<MaterialUse> = emptyList(),
    val photos: List<JobPhoto> = emptyList(),
    val notes: String = "",
    val completedAt: Long? = null,
    val clientID: String? = null,
    val vehicleID: String? = null,
    val discount: Int = 0,
    /** Offer the discount came from (snapshot: later offer edits never reprice the order). */
    val offerId: String? = null,
    val offerName: String? = null,
    /** Why a manual discount was given. */
    val discountReason: String? = null,
    val checkIn: CheckInRecord? = null,
    val handover: HandoverRecord? = null,
    val invoice: InvoiceRecord? = null,
    val history: List<JobEvent> = emptyList(),
) {
    /** Final amount after discount. */
    val total: Int get() = max(price - discount, 0)

    val completedStepCount: Int get() = steps.count { it.isDone }

    val progress: Double
        // An order without a checklist is complete once the work is finished.
        get() = if (steps.isEmpty()) (if (status == JobStatus.READY || status == JobStatus.DONE) 1.0 else 0.0) else completedStepCount.toDouble() / steps.size

    fun loggedSeconds(now: Long = System.currentTimeMillis()): Int =
        steps.sumOf { it.liveSeconds(now) }
}

/* -------------------------------------------------------------------------- */
/* People                                                                     */
/* -------------------------------------------------------------------------- */

@Serializable
data class StaffMember(
    val id: String = newId(),
    val fullName: String,
    val email: String,
    val role: StaffRole = StaffRole.MASTER,
    val initials: String,
    /** Jobs the master aims to finish per shift; drives the ring gauge. */
    val dailyTarget: Int = 6,
    /** A person who left keeps their records, but can no longer sign in. */
    val isActive: Boolean = true,
    val createdAt: Long = System.currentTimeMillis(),
)

@Serializable
data class ShiftRecord(
    val id: String = newId(),
    val staffID: String? = null,
    val start: Long,
    val end: Long? = null,
) {
    fun durationSeconds(now: Long = System.currentTimeMillis()): Int =
        (((end ?: now) - start) / 1000).toInt()
}

@Serializable
data class Customer(
    val id: String = newId(),
    val fullName: String,
    val phone: String,
    val email: String = "",
    val note: String = "",
    val createdAt: Long = System.currentTimeMillis(),
) {
    val initials: String
        get() = fullName.split(" ").take(2)
            .mapNotNull { it.firstOrNull()?.toString() }
            .joinToString("").uppercase()
}

@Serializable
data class Vehicle(
    val id: String = newId(),
    val customerID: String,
    val model: String,
    val plate: String,
    val year: String = "",
    val color: String = "",
    val assetName: String = "",
) {
    val displayTitle: String get() = if (year.isEmpty()) model else "$model, $year"
}

/* -------------------------------------------------------------------------- */
/* Leads                                                                      */
/* -------------------------------------------------------------------------- */

/**
 * Where an incoming request came from. Messenger integrations are deliberately
 * absent: the studio works through calls, its own site and word of mouth.
 */
@Serializable
enum class LeadSource {
    @SerialName("phone") PHONE,
    @SerialName("site") SITE,
    @SerialName("instagram") SOCIAL,
    @SerialName("referral") REFERRAL,
    @SerialName("walkIn") WALK_IN,
    @SerialName("repeatVisit") REPEAT_VISIT;

    val title: String
        get() = when (this) {
            PHONE -> L10n.t("Telefonas", "Phone", "Телефон")
            SITE -> L10n.t("Svetainė", "Website", "Сайт")
            SOCIAL -> L10n.t("Soc. tinklai", "Social", "Соцсети")
            REFERRAL -> L10n.t("Rekomendacija", "Referral", "Рекомендация")
            WALK_IN -> L10n.t("Atvyko pats", "Walk-in", "Приехал сам")
            REPEAT_VISIT -> L10n.t("Pakartotinis vizitas", "Returning", "Повторный визит")
        }
}

/**
 * An incoming request that has not become an order yet. Deliberately flat —
 * no funnel, no stages. One tap on «Book» turns it into a client + order.
 */
@Serializable
data class Lead(
    val id: String = newId(),
    val fullName: String,
    val phone: String,
    val vehicleModel: String = "",
    val serviceName: String = "",
    val source: LeadSource = LeadSource.PHONE,
    val callbackAt: Long? = null,
    val note: String = "",
    val createdAt: Long = System.currentTimeMillis(),
    val isConverted: Boolean = false,
    val convertedJobID: String? = null,
)

/**
 * A client whose personal data was erased (iPhone "Anonymise"): kept only as an
 * anonymous row behind old orders, never listed or counted. Same rule as iOS and web.
 */
val Customer.isErased: Boolean
    get() = phone.isBlank() && fullName in setOf("Pašalintas klientas", "Deleted client", "Удалённый клиент")

/* -------------------------------------------------------------------------- */
/* Money                                                                      */
/* -------------------------------------------------------------------------- */

@Serializable
enum class PaymentMethod {
    @SerialName("cash") CASH,
    @SerialName("card") CARD,
    @SerialName("transfer") TRANSFER,
    @SerialName("online") ONLINE;

    val title: String
        get() = when (this) {
            CASH -> L10n.t("Grynieji", "Cash", "Наличные")
            CARD -> L10n.t("Kortelė", "Card", "Карта")
            TRANSFER -> L10n.t("Pavedimas", "Bank transfer", "Перевод")
            ONLINE -> L10n.t("Internetu", "Online", "Онлайн")
        }
}

@Serializable
enum class PaymentStatus {
    @SerialName("paid") PAID,
    @SerialName("pending") PENDING,
    @SerialName("failed") FAILED,
    @SerialName("refunded") REFUNDED,
}

/**
 * Money received against an order. Financial records are append-only: a refund
 * is a linked payment with a negative amount, never an edit or a deletion.
 */
@Serializable
data class Payment(
    val id: String = newId(),
    val jobID: String,
    val amount: Int,
    val method: PaymentMethod,
    val note: String = "",
    val date: Long = System.currentTimeMillis(),
    val receivedBy: String = "",
    val status: PaymentStatus = PaymentStatus.PAID,
    val externalID: String = "",
    val provider: String = "",
    /** Guards against double charges on retries and double taps. */
    val idempotencyKey: String = "",
    val refundOf: String? = null,
) {
    val isRefund: Boolean get() = refundOf != null
}

@Serializable
data class ServiceItem(
    val id: String = newId(),
    val name: String,
    val price: Int,
    val hours: Double,
    val steps: List<String>,
    val assetName: String = "",
    val repeatMonths: Int? = null,
    /** The physical zone this service is done in (Studio → Price list); older records have none. */
    val zoneId: String? = null,
)

/* -------------------------------------------------------------------------- */
/* Warehouse                                                                  */
/* -------------------------------------------------------------------------- */

@Serializable
enum class InventoryCategory {
    @SerialName("chemicals") CHEMICALS,
    @SerialName("polish") POLISH,
    @SerialName("consumables") CONSUMABLES,
    @SerialName("equipment") EQUIPMENT;

    val title: String
        get() = when (this) {
            CHEMICALS -> L10n.t("Chemija", "Chemicals", "Химия")
            POLISH -> L10n.t("Poliravimo pastos", "Polishes", "Полироли")
            CONSUMABLES -> L10n.t("Eksploatacinės medžiagos", "Consumables", "Расходники")
            EQUIPMENT -> L10n.t("Įranga", "Equipment", "Инвентарь")
        }
}

@Serializable
data class InventoryItem(
    val id: String = newId(),
    val name: String,
    val subtitle: String = "",
    val category: InventoryCategory,
    val unit: String,
    val quantity: Double,
    val capacity: Double,
    /** Below this level the item is flagged as running out. */
    val lowThreshold: Double,
    val pricePerUnit: Int,
    /** Product photo, stored as a file name inside the protected photos folder. */
    val photoFileName: String? = null,
    /** Who the studio buys it from, and where the order e-mail goes. */
    val supplier: String = "",
    val supplierEmail: String = "",
) {
    val hasPhoto: Boolean get() = photoFileName != null

    val fillRatio: Double
        get() = if (capacity <= 0) 0.0 else min(1.0, max(0.0, quantity / capacity))

    val isLow: Boolean get() = quantity <= lowThreshold

    val quantityText: String
        get() {
            val rounded = Math.round(quantity).toDouble()
            return if (abs(quantity - rounded) < 0.01) "${rounded.toInt()} $unit"
            else String.format(java.util.Locale.ROOT, "%.1f %s", quantity, unit)
        }
}

@Serializable
data class StockMovement(
    val id: String = newId(),
    val itemName: String,
    val kind: Kind,
    val quantity: Double,
    val unit: String,
    val reason: String,
    val date: Long = System.currentTimeMillis(),
) {
    @Serializable
    enum class Kind {
        @SerialName("issued") ISSUED,
        @SerialName("received") RECEIVED;

        val title: String get() = if (this == ISSUED) L10n.t("Nurašymas", "Write-off", "Списание") else L10n.t("Gavimas", "Receipt", "Поступление")
    }
}

/* -------------------------------------------------------------------------- */
/* Audit                                                                      */
/* -------------------------------------------------------------------------- */

enum class AuditGroup(private val tr: Tr) {
    ALL(Tr("Visi", "All", "Все")),
    OPERATIONS(Tr("Operacijos", "Operations", "Операции")),
    MONEY(Tr("Pinigai", "Money", "Деньги")),
    ACCESS(Tr("Prieiga", "Access", "Доступ"));

    val title: String get() = tr.value
}

@Serializable
enum class AuditAction(private val tr: Tr, val group: AuditGroup) {
    @SerialName("signIn") SIGN_IN(Tr("Prisijungimas", "Signed in", "Вход в систему"), AuditGroup.ACCESS),
    @SerialName("signInFailed") SIGN_IN_FAILED(Tr("Nepavykęs prisijungimas", "Sign-in failed", "Неудачный вход"), AuditGroup.ACCESS),
    @SerialName("signOut") SIGN_OUT(Tr("Atsijungimas", "Signed out", "Выход из системы"), AuditGroup.ACCESS),
    @SerialName("jobCreated") JOB_CREATED(Tr("Užsakymas sukurtas", "Order created", "Заказ создан"), AuditGroup.OPERATIONS),
    @SerialName("jobUpdated") JOB_UPDATED(Tr("Užsakymas pakeistas", "Order updated", "Заказ изменён"), AuditGroup.OPERATIONS),
    @SerialName("jobDeleted") JOB_DELETED(Tr("Užsakymas pašalintas", "Order removed", "Заказ удалён"), AuditGroup.OPERATIONS),
    @SerialName("jobCheckedIn") JOB_CHECKED_IN(Tr("Automobilis priimtas", "Car checked in", "Авто принято"), AuditGroup.OPERATIONS),
    @SerialName("jobHandedOver") JOB_HANDED_OVER(Tr("Automobilis atiduotas", "Car handed over", "Авто выдано"), AuditGroup.OPERATIONS),
    @SerialName("jobReopened") JOB_REOPENED(Tr("Grąžinimas į darbą", "Reopen work", "Возврат в работу"), AuditGroup.OPERATIONS),
    @SerialName("paymentTaken") PAYMENT_TAKEN(Tr("Mokėjimas priimtas", "Payment received", "Принята оплата"), AuditGroup.MONEY),
    @SerialName("paymentRefunded") PAYMENT_REFUNDED(Tr("Mokėjimo grąžinimas", "Payment refund", "Возврат оплаты"), AuditGroup.MONEY),
    @SerialName("invoiceIssued") INVOICE_ISSUED(Tr("Išrašyta sąskaita", "Invoice issued", "Выставлен счёт"), AuditGroup.MONEY),
    @SerialName("clientCreated") CLIENT_CREATED(Tr("Klientas pridėtas", "Client added", "Клиент добавлен"), AuditGroup.OPERATIONS),
    @SerialName("clientUpdated") CLIENT_UPDATED(Tr("Klientas pakeistas", "Client updated", "Клиент изменён"), AuditGroup.OPERATIONS),
    @SerialName("leadCreated") LEAD_CREATED(Tr("Užklausa priimta", "Lead received", "Заявка принята"), AuditGroup.OPERATIONS),
    @SerialName("leadConverted") LEAD_CONVERTED(Tr("Užklausa užregistruota", "Lead booked", "Заявка записана"), AuditGroup.OPERATIONS),
    @SerialName("leadDeleted") LEAD_DELETED(Tr("Užklausa pašalinta", "Lead deleted", "Заявка удалена"), AuditGroup.OPERATIONS),
    @SerialName("priceChanged") PRICE_CHANGED(Tr("Pakeista kaina", "Price changed", "Изменена цена"), AuditGroup.MONEY),
    @SerialName("structureChanged") STRUCTURE_CHANGED(Tr("Pakeistos zonos ir boksai", "Zones and bays changed", "Изменены зоны и боксы"), AuditGroup.OPERATIONS),
    @SerialName("cashClosed") CASH_CLOSED(Tr("Kasa uždaryta", "Cash drawer closed", "Касса закрыта"), AuditGroup.MONEY),
    @SerialName("discountApplied") DISCOUNT_APPLIED(Tr("Pritaikyta nuolaida", "Discount applied", "Применена скидка"), AuditGroup.MONEY),
    @SerialName("offerChanged") OFFER_CHANGED(Tr("Pakeista akcija", "Offer changed", "Изменена акция"), AuditGroup.MONEY),
    @SerialName("inventoryCreated") INVENTORY_CREATED(Tr("Pozicija pridėta", "Item added", "Позиция добавлена"), AuditGroup.OPERATIONS),
    @SerialName("inventoryUpdated") INVENTORY_UPDATED(Tr("Pozicija pakeista", "Item updated", "Позиция изменена"), AuditGroup.OPERATIONS),
    @SerialName("inventoryDeleted") INVENTORY_DELETED(Tr("Pozicija pašalinta", "Item removed", "Позиция удалена"), AuditGroup.OPERATIONS),
    @SerialName("materialUsed") MATERIAL_USED(Tr("Nurašyta medžiaga", "Material written off", "Списан материал"), AuditGroup.OPERATIONS),
    @SerialName("stockOrdered") STOCK_ORDERED(Tr("Užsakymas tiekėjui", "Supplier order", "Заказ поставщику"), AuditGroup.OPERATIONS),
    @SerialName("photoAdded") PHOTO_ADDED(Tr("Pridėta nuotrauka", "Photo added", "Добавлено фото"), AuditGroup.OPERATIONS),
    @SerialName("photoRemoved") PHOTO_REMOVED(Tr("Pašalinta nuotrauka", "Photo removed", "Удалено фото"), AuditGroup.OPERATIONS),
    @SerialName("dataExported") DATA_EXPORTED(Tr("Duomenų eksportas", "Data exported", "Выгрузка данных"), AuditGroup.ACCESS),
    @SerialName("consentGranted") CONSENT_GRANTED(Tr("Sutikimas duotas", "Consent given", "Согласие дано"), AuditGroup.ACCESS),
    @SerialName("consentRevoked") CONSENT_REVOKED(Tr("Sutikimas atšauktas", "Consent withdrawn", "Согласие отозвано"), AuditGroup.ACCESS),
    @SerialName("sessionRevoked") SESSION_REVOKED(Tr("Sesija baigta", "Session ended", "Сессия завершена"), AuditGroup.ACCESS),
    @SerialName("staffCreated") STAFF_CREATED(Tr("Darbuotojas pridėtas", "Staff member added", "Сотрудник добавлен"), AuditGroup.ACCESS),
    @SerialName("staffUpdated") STAFF_UPDATED(Tr("Darbuotojas pakeistas", "Staff member updated", "Сотрудник изменён"), AuditGroup.ACCESS),
    @SerialName("staffDeactivated") STAFF_DEACTIVATED(Tr("Prieiga uždaryta", "Access closed", "Доступ закрыт"), AuditGroup.ACCESS),
    @SerialName("passwordChanged") PASSWORD_CHANGED(Tr("Slaptažodis pakeistas", "Password changed", "Пароль изменён"), AuditGroup.ACCESS),
    @SerialName("settingsChanged") SETTINGS_CHANGED(Tr("Pakeisti nustatymai", "Settings changed", "Изменены настройки"), AuditGroup.ACCESS),
    @SerialName("assistantAction") ASSISTANT_ACTION(Tr("Senio veiksmas", "Senis action", "Действие Сениса"), AuditGroup.OPERATIONS);

    val title: String get() = tr.value

    /** Security events are drawn in crimson in the journal. */
    val isSecurity: Boolean get() = group == AuditGroup.ACCESS
}

@Serializable
data class AuditEvent(
    val id: String = newId(),
    val date: Long = System.currentTimeMillis(),
    val action: AuditAction,
    val actor: String,
    val actorRole: StaffRole,
    val objectName: String = "",
    val details: String = "",
    val objectID: String? = null,
)

/* -------------------------------------------------------------------------- */
/* Consent, sessions, settings                                                */
/* -------------------------------------------------------------------------- */

@Serializable
enum class ConsentType {
    @SerialName("dataProcessing") DATA_PROCESSING,
    @SerialName("marketing") MARKETING,
    @SerialName("analytics") ANALYTICS;

    val title: String
        get() = when (this) {
            DATA_PROCESSING -> L10n.t("Asmens duomenų tvarkymas", "Personal data processing", "Обработка персональных данных")
            MARKETING -> L10n.t("Naujienlaiškiai ir priminimai", "Newsletters and reminders", "Рассылки и напоминания")
            ANALYTICS -> L10n.t("Naudojimo analitika", "Usage analytics", "Аналитика использования")
        }

    val detail: String
        get() = when (this) {
            DATA_PROCESSING ->
                L10n.t("Studijos klientų vardų, telefonų, automobilių ir aptarnavimo istorijos saugojimas.", "Storing the names, phones, cars and service history of studio clients.", "Хранение имён, телефонов, автомобилей и истории обслуживания клиентов студии.")
            MARKETING -> L10n.t("Priminimai apie pakartotinį vizitą ir specialius studijos pasiūlymus.", "Reminders about repeat visits and special studio offers.", "Напоминания о повторном визите и специальных предложениях студии.")
            ANALYTICS -> L10n.t("Nuasmeninta programėlės veikimo statistika studijos viduje.", "Anonymised in-studio app usage statistics.", "Обезличенная статистика работы приложения внутри студии.")
        }

    /** Nothing is pre-ticked; exactly one item is required. */
    val isRequired: Boolean get() = this == DATA_PROCESSING
}

@Serializable
data class ConsentRecord(
    val id: String = newId(),
    val type: ConsentType,
    val isGranted: Boolean,
    val date: Long = System.currentTimeMillis(),
    val email: String = "",
    val source: String = "sign_in",
    val policyVersion: String = "1.0",
)

@Serializable
enum class SessionEndReason {
    @SerialName("active") ACTIVE,
    @SerialName("signedOut") SIGNED_OUT,
    @SerialName("revoked") REVOKED,
    @SerialName("expired") EXPIRED;

    val title: String
        get() = when (this) {
            ACTIVE -> L10n.t("Aktyvi", "Active", "Активна")
            SIGNED_OUT -> L10n.t("Atsijungta", "Signed out", "Выход")
            REVOKED -> L10n.t("Atšaukta", "Revoked", "Отозвана")
            EXPIRED -> L10n.t("Pasibaigusi", "Expired", "Истекла")
        }
}

@Serializable
data class SessionRecord(
    val id: String = newId(),
    val accountEmail: String,
    val deviceName: String,
    val startedAt: Long = System.currentTimeMillis(),
    val lastSeenAt: Long = System.currentTimeMillis(),
    val endedAt: Long? = null,
    val endReason: SessionEndReason = SessionEndReason.ACTIVE,
) {
    val isActive: Boolean get() = endedAt == null
}

@Serializable
enum class NotificationKind {
    @SerialName("security") SECURITY,
    @SerialName("orders") ORDERS,
    @SerialName("inventory") INVENTORY,
    @SerialName("money") MONEY;

    val title: String
        get() = when (this) {
            SECURITY -> L10n.t("Saugumas", "Security", "Безопасность")
            ORDERS -> L10n.t("Užsakymai ir rezervacijos", "Orders and bookings", "Заказы и записи")
            INVENTORY -> L10n.t("Sandėlis", "Stock", "Склад")
            MONEY -> L10n.t("Mokėjimai ir skolos", "Payments and debts", "Оплаты и долги")
        }

    val detail: String
        get() = when (this) {
            SECURITY -> L10n.t("Prisijungimai, slaptažodžio keitimas, atšauktos sesijos.", "Sign-ins, password changes, revoked sessions.", "Входы, смена пароля, отозванные сессии.")
            ORDERS -> L10n.t("Naujos rezervacijos, automobilių priėmimas ir atidavimas.", "New bookings, car check-in and handover.", "Новые записи, приёмка и выдача авто.")
            INVENTORY -> L10n.t("Baigiančios medžiagos ir tiekimai.", "Materials running low and deliveries.", "Материалы на исходе и поставки.")
            MONEY -> L10n.t("Mokėjimai, grąžinimai ir neapmokėti užsakymai.", "Payments, refunds and unpaid orders.", "Оплаты, возвраты и неоплаченные заказы.")
        }
}

@Serializable
data class AppNotification(
    val id: String = newId(),
    val kind: NotificationKind,
    val title: String,
    val message: String,
    val date: Long = System.currentTimeMillis(),
    val isRead: Boolean = false,
)

@Serializable
enum class AppAppearance {
    @SerialName("system") SYSTEM,
    @SerialName("light") LIGHT,
    @SerialName("dark") DARK;

    val title: String
        get() = when (this) {
            SYSTEM -> L10n.t("Sistemos", "System", "Системная")
            LIGHT -> L10n.t("Šviesi", "Light", "Светлая")
            DARK -> L10n.t("Tamsi", "Dark", "Тёмная")
        }
}

@Serializable
data class AppSettings(
    val isAppLockEnabled: Boolean = false,
    /** Security notifications are always on and have no switch. */
    val enabledNotificationKinds: List<NotificationKind> = NotificationKind.entries.toList(),
    val auditRetentionDays: Int = 180,
    /** The app opens DARK: dark is the designed palette and it lives in a bay. */
    val appearance: AppAppearance = AppAppearance.DARK,
    val language: AppLanguage = AppLanguage.LT,
    val pinnedStudioSections: List<String> = emptyList(),
)

/* -------------------------------------------------------------------------- */
/* Data subject requests                                                      */
/* -------------------------------------------------------------------------- */

@Serializable
enum class DataRequestKind {
    @SerialName("access") ACCESS,
    @SerialName("correction") CORRECTION,
    @SerialName("deletion") DELETION,
    @SerialName("objection") OBJECTION;

    val title: String
        get() = when (this) {
            ACCESS -> L10n.t("Pateikti duomenis", "Provide data", "Выдать данные")
            CORRECTION -> L10n.t("Ištaisyti duomenis", "Correct data", "Исправить данные")
            DELETION -> L10n.t("Ištrinti duomenis", "Delete data", "Удалить данные")
            OBJECTION -> L10n.t("Atšaukti sutikimą", "Withdraw consent", "Отозвать согласие")
        }
}

@Serializable
enum class DataRequestStatus {
    @SerialName("new") NEW,
    @SerialName("inProgress") IN_PROGRESS,
    @SerialName("completed") COMPLETED,
    @SerialName("rejected") REJECTED;

    val title: String
        get() = when (this) {
            NEW -> L10n.t("Naujas", "New", "Новое")
            IN_PROGRESS -> L10n.t("Vykdoma", "In progress", "В работе")
            COMPLETED -> L10n.t("Įvykdyta", "Completed", "Выполнено")
            REJECTED -> L10n.t("Atmesta", "Rejected", "Отклонено")
        }
}

@Serializable
data class DataRequest(
    val id: String = newId(),
    val kind: DataRequestKind,
    val subjectName: String,
    val contact: String,
    val details: String = "",
    val status: DataRequestStatus = DataRequestStatus.NEW,
    val createdAt: Long = System.currentTimeMillis(),
    val dueAt: Long,
    val closedAt: Long? = null,
    val resolution: String = "",
) {
    val isOverdue: Boolean get() = closedAt == null && dueAt < System.currentTimeMillis()

    val daysLeft: Int
        get() = Math.ceil((dueAt - System.currentTimeMillis()) / 86_400_000.0).toInt()

    companion object {
        /** Statutory answer window in days (GDPR Art. 12: one month). */
        const val DEADLINE_DAYS = 30
    }
}

/* -------------------------------------------------------------------------- */
/* Studio profile & search                                                    */
/* -------------------------------------------------------------------------- */

/** Seller requisites printed on invoices: legal name, company code, VAT code. */
fun StudioProfile.requisites(): String = listOfNotNull(
    legalName.takeIf { it.isNotBlank() },
    inn.takeIf { it.isNotBlank() }?.let { L10n.t("Įmonės kodas $it", "Company code $it", "Код предприятия $it") },
    vatCode.takeIf { it.isNotBlank() }?.let { L10n.t("PVM kodas $it", "VAT code $it", "Код НДС $it") },
).joinToString(" · ")

/**
 * Picture for a car, from the make the front desk typed ("Audi A6" → audi).
 * Unknown makes get the neutral placeholder rather than somebody else's car.
 */
@Suppress("UNUSED_PARAMETER")
fun vehicleAsset(model: String): String = ""  // no stock car pictures

@Serializable
data class StudioProfile(
    val name: String = "Unique Motorworks",
    val legalName: String = "UAB „Estetika automobiliui“",
    /** Lithuanian company code (įmonės kodas). Key name kept for stored data. */
    val inn: String = "305094323",
    /** VAT payer code (PVM mokėtojo kodas, e.g. LT100012345678). Invoices show VAT only when set. */
    val vatCode: String = "",
    val address: String = "Priestočio g. 9, LT-92228 Klaipėda",
    val phone: String = "+370 616 72999",
    val email: String = "labas@uniquemotorworks.lt",
    val website: String = "uniquemotorworks.lt",
    val operatorName: String = "",
)

/** A hit of the front-desk global search: by plate, phone or name. */
data class SearchHit(
    val id: String,
    val isJob: Boolean,
    val title: String,
    val subtitle: String,
)


/** One prepared order per supplier for everything that is running low. */
data class SupplierOrderLine(val name: String, val amount: Double, val unit: String)

data class SupplierOrder(
    val supplier: String,
    val email: String,
    val lines: List<SupplierOrderLine>,
    val subject: String,
    val body: String,
    /** null when the supplier has no valid e-mail — the text can still be copied. */
    val mailto: String?,
)

fun supplierOrders(items: List<InventoryItem>, studioName: String, phone: String): List<SupplierOrder> =
    items.groupBy { it.supplier.trim() to it.supplierEmail.trim().lowercase() }.map { (key, list) ->
        val (supplier, email) = key
        val lines = list.map { item ->
            val amount = Math.round(maxOf(item.capacity - item.quantity, 0.0) * 100) / 100.0
            SupplierOrderLine(item.name, if (amount > 0) amount else 1.0, item.unit)
        }
        val subject = "Užsakymas — $studioName"
        val body = buildString {
            append("Laba diena,\n\nnorėtume užsakyti:\n")
            lines.forEach { append("• ${it.name} — ${Fmt.decimal(it.amount)} ${it.unit}\n") }
            append("\nAčiū,\n$studioName\n$phone")
        }
        fun enc(text: String) = java.net.URLEncoder.encode(text, "UTF-8").replace("+", "%20")
        val valid = Regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$").matches(email)
        SupplierOrder(
            supplier = supplier.ifEmpty { L10n.t("Tiekėjas nenurodytas", "No supplier set", "Поставщик не указан") },
            email = email,
            lines = lines,
            subject = subject,
            body = body,
            mailto = if (valid) "mailto:$email?subject=${enc(subject)}&body=${enc(body)}" else null,
        )
    }

/**
 * Senis — tasks, reminders, notes, decisions, logged issues and the
 * conversation history. Synced between devices like every other collection;
 * same wire shape as the web and iOS ("createdAt", "dueAt", "closedAt" are dates).
 */
@Serializable
data class SenisRecord(
    val id: String = newId(),
    /** task | reminder | note | decision | issue | chat */
    val kind: String,
    val text: String,
    val createdAt: Long = System.currentTimeMillis(),
    val createdBy: String = "",
    val createdByID: String = "",
    val assignee: String = "",
    val dueAt: Long? = null,
    val closedAt: Long? = null,
    /** critical | high | normal | low */
    val priority: String = "normal",
    /** open | done */
    val status: String = "open",
    val jobID: String? = null,
    val plate: String = "",
    val customerID: String? = null,
)
