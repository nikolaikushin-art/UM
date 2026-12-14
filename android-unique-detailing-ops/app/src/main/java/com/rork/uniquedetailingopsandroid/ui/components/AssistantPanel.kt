package com.rork.uniquedetailingopsandroid.ui.components

import com.rork.uniquedetailingopsandroid.data.Brain
import kotlinx.coroutines.launch
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.AssistantEngine
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.SenisCore
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.data.SupplierOrder
import com.rork.uniquedetailingopsandroid.ui.screens.SupplierOrdersSheet
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.UMIcons

/** The assistant mark in brand chrome: the same solid red as the primary buttons. */
@Composable
private fun AssistantBadge(size: Int, iconSize: Int) {
    val accent = Brand.colors.accent
    Box(
        Modifier
            .size(size.dp)
            .clip(CircleShape)
            .background(Brush.verticalGradient(listOf(accent, accent.copy(alpha = 0.82f))))
            .border(1.dp, Color.White.copy(alpha = 0.18f), CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(UMIcons.Assistant, contentDescription = null, tint = Color.White, modifier = Modifier.size(iconSize.dp))
    }
}

/** Floating button, bottom-right, above the tab bar, with the guard's count. */
@Composable
fun AssistantButton(onClick: () -> Unit, modifier: Modifier = Modifier, attention: Int = 0) {
    val title = if (attention > 0) "Senis · $attention" else "Senis"
    Box(modifier.semantics { contentDescription = title }) {
        Box(
            Modifier
                .shadow(14.dp, CircleShape)
                .clip(CircleShape)
                .pressable(onClick = onClick),
        ) {
            AssistantBadge(size = 52, iconSize = 22)
        }
        if (attention > 0) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .size(20.dp)
                    .clip(CircleShape)
                    .background(Color.White),
                contentAlignment = Alignment.Center,
            ) {
                Text(if (attention > 9) "9+" else attention.toString(), fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Brand.colors.accent)
            }
        }
    }
}

private data class Message(
    val id: Int,
    val fromMe: Boolean,
    val text: String,
    val reply: AssistantEngine.Reply? = null,
    val spent: Boolean = false,
)

/**
 * The assistant panel. Everything runs on this device (see AssistantEngine):
 * no outside AI, no keys, nothing sent anywhere.
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class, ExperimentalFoundationApi::class)
@Composable
fun AssistantPanel(
    store: AppStore,
    state: StudioState,
    session: AssistantEngine.Session,
    onOpenJob: (String) -> Unit,
    onNavigate: (String) -> Boolean,
    onDismiss: () -> Unit,
) {
    val clipboard = LocalClipboardManager.current
    val messages = remember { mutableStateListOf<Message>() }
    var nextID by remember { mutableStateOf(1) }
    var draft by remember { mutableStateOf("") }
    var orders by remember { mutableStateOf<List<SupplierOrder>?>(null) }
    val list = rememberLazyListState()
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()

    fun push(reply: AssistantEngine.Reply) {
        messages.add(Message(nextID++, false, reply.text, reply))
        if (reply.supplierOrders.isNotEmpty()) orders = reply.supplierOrders
    }

    fun context() = AssistantEngine.Context(
        store = store,
        session = session,
        openJob = { id -> onDismiss(); onOpenJob(id) },
        navigate = { target -> onNavigate(target).also { if (it) onDismiss() } },
        copy = { text -> clipboard.setText(AnnotatedString(text)) },
    )

    fun ask(text: String) {
        val clean = text.trim()
        if (clean.isEmpty()) return
        messages.add(Message(nextID++, true, clean))
        draft = ""
        val reply = AssistantEngine.answer(context(), clean)
        if (reply.unknown) {
            // Not understood on the device: ask Senis' big brain on the studio server.
            val id = nextID++
            val history = messages.takeLast(7).dropLast(1).map { Brain.Turn(it.fromMe, it.text) }
            messages.add(Message(id, false, L10n.t("Galvoju…", "Thinking…", "Думаю…"), AssistantEngine.Reply("")))
            scope.launch {
                val text = Brain.ask(store.syncConfig.value, clean, history, store.state.value.role.name.lowercase(), store.state.value.account?.fullName ?: "", store.userToken)
                val final = if (text != null) {
                    // The AI may prepare actions as "DO: <command>"; the device engine turns
                    // each into its usual reply with a confirm button — nothing runs unconfirmed.
                    val (said, commands) = Brain.splitCommands(text)
                    val done = commands.map { AssistantEngine.answer(context(), it) }.filter { !it.unknown }
                    val merged = AssistantEngine.Reply(
                        text = (listOf(said) + done.map { it.text }).filter { it.isNotBlank() }.joinToString("\n\n"),
                        items = done.flatMap { it.items },
                        actions = done.flatMap { it.actions },
                        suggestions = done.lastOrNull()?.suggestions ?: emptyList(),
                        supplierOrders = done.flatMap { it.supplierOrders },
                        plain = true,
                    )
                    if (merged.supplierOrders.isNotEmpty()) orders = merged.supplierOrders
                    merged
                } else reply
                val index = messages.indexOfFirst { it.id == id }
                if (index >= 0) messages[index] = messages[index].copy(text = final.text, reply = final)
                SenisCore.logChat(context(), listOf(SenisCore.ChatLine(true, clean), SenisCore.ChatLine(false, final.text)))
            }
            return
        }
        SenisCore.logChat(context(), listOf(SenisCore.ChatLine(true, clean), SenisCore.ChatLine(false, reply.text)))
        push(reply)
    }

    fun run(message: Message, action: AssistantEngine.Action) {
        if (action.kind == AssistantEngine.Kind.CONFIRM) {
            val index = messages.indexOfFirst { it.id == message.id }
            if (index >= 0) messages[index] = messages[index].copy(spent = true)
        }
        action.run()?.let { push(it) }
    }

    LaunchedEffect(Unit) {
        if (messages.isEmpty()) push(AssistantEngine.welcome(context()))
    }
    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty()) list.animateScrollToItem(messages.size - 1)
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheet,
        containerColor = Brand.colors.surface,
        contentColor = Brand.colors.textPrimary,
        dragHandle = null,
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .fillMaxHeight(0.88f)
                .windowInsetsPadding(WindowInsets.navigationBars.union(WindowInsets.ime)),
        ) {
            // Header
            Row(
                Modifier.fillMaxWidth().padding(start = 16.dp, end = 6.dp, top = 12.dp, bottom = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                AssistantBadge(size = 36, iconSize = 18)
                Column(Modifier.weight(1f)) {
                    Text("Senis", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                    Text(L10n.t("Studijos skaitmeninis kolega", "The studio's digital colleague", "Цифровой коллега студии"), fontSize = 12.sp, color = Brand.colors.textTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Box(Modifier.size(48.dp).clip(CircleShape).pressable(onClick = onDismiss), contentAlignment = Alignment.Center) {
                    Icon(Icons.Filled.Close, contentDescription = L10n.t("Uždaryti", "Close", "Закрыть"), tint = Brand.colors.textSecondary, modifier = Modifier.size(20.dp))
                }
            }
            RowDivider()

            // Conversation
            LazyColumn(
                state = list,
                modifier = Modifier.weight(1f).fillMaxWidth(),
                contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                items(messages, key = { it.id }) { message ->
                    if (message.fromMe) {
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                            Text(
                                message.text,
                                fontSize = 14.sp,
                                color = Color.White,
                                modifier = Modifier
                                    .widthIn(max = 300.dp)
                                    .clip(RoundedCornerShape(18.dp, 18.dp, 6.dp, 18.dp))
                                    .background(Brand.colors.accent)
                                    .padding(horizontal = 14.dp, vertical = 8.dp),
                            )
                        }
                    } else {
                        ReplyBubble(
                            message = message,
                            isLast = message.id == messages.lastOrNull()?.id,
                            onOpenJob = { id -> onDismiss(); onOpenJob(id) },
                            onAction = { run(message, it) },
                            onSuggestion = { ask(it) },
                        )
                    }
                }
            }

            // Quick commands right above the input, where the thumb is.
            val suggestions = messages.lastOrNull { !it.fromMe }?.reply?.suggestions.orEmpty()
            if (suggestions.isNotEmpty()) {
                RowDivider()
                Row(
                    Modifier
                        .fillMaxWidth()
                        .horizontalScroll(androidx.compose.foundation.rememberScrollState())
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    suggestions.forEach { suggestion ->
                        Text(
                            suggestion,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Medium,
                            color = Brand.colors.textPrimary,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(Brand.colors.surfaceElevated)
                                .border(1.dp, Brand.colors.divider, CircleShape)
                                .pressable { ask(suggestion) }
                                .padding(horizontal = 14.dp, vertical = 9.dp),
                        )
                    }
                }
            }

            // Composer
            RowDivider()
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                BasicTextField(
                    value = draft,
                    onValueChange = { draft = it },
                    singleLine = true,
                    textStyle = TextStyle(fontSize = 15.sp, color = Brand.colors.textPrimary),
                    cursorBrush = SolidColor(Brand.colors.accent),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(onSend = { ask(draft) }),
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 44.dp)
                        .clip(RoundedCornerShape(22.dp))
                        .background(Brand.colors.surfaceElevated)
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    decorationBox = { inner ->
                        Box {
                            if (draft.isEmpty()) Text(L10n.t("Seni, …", "Ask Senis…", "Сенис, …"), fontSize = 15.sp, color = Brand.colors.textTertiary)
                            inner()
                        }
                    },
                )
                val canSend = draft.isNotBlank()
                Box(
                    Modifier
                        .size(44.dp)
                        .clip(CircleShape)
                        .background(if (canSend) Brand.colors.accent else Brand.colors.accent.copy(alpha = 0.3f))
                        .pressable(enabled = canSend) { ask(draft) }
                        .semantics { contentDescription = L10n.t("Siųsti", "Send", "Отправить") },
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Filled.ArrowUpward, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
                }
            }
        }
    }

    orders?.let { SupplierOrdersSheet(it) { orders = null } }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ReplyBubble(
    message: Message,
    isLast: Boolean,
    onOpenJob: (String) -> Unit,
    onAction: (AssistantEngine.Action) -> Unit,
    onSuggestion: (String) -> Unit,
) {
    val reply = message.reply
    Column(Modifier.fillMaxWidth(0.96f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(message.text, fontSize = 14.sp, lineHeight = 20.sp, color = Brand.colors.textPrimary)
        if (reply != null && reply.items.isNotEmpty()) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .border(1.dp, Brand.colors.divider, RoundedCornerShape(14.dp))
                    .background(Brand.colors.surfaceElevated.copy(alpha = 0.6f)),
            ) {
                reply.items.forEachIndexed { index, item ->
                    if (index > 0) RowDivider()
                    val rowModifier = Modifier.fillMaxWidth().let { base ->
                        val id = item.jobID
                        if (id != null) base.pressable { onOpenJob(id) } else base
                    }
                    Row(rowModifier.padding(horizontal = 12.dp, vertical = 9.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        val dot = when (item.tone) {
                            AssistantEngine.Tone.WARN -> Brand.colors.warning
                            AssistantEngine.Tone.OK -> Brand.colors.success
                            AssistantEngine.Tone.ACCENT -> Brand.colors.accent
                            null -> Brand.colors.textTertiary.copy(alpha = 0.5f)
                        }
                        Box(Modifier.padding(top = 6.dp).size(6.dp).clip(CircleShape).background(dot))
                        Column(Modifier.weight(1f)) {
                            Text(item.title, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            if (item.detail.isNotEmpty()) Text(item.detail, fontSize = 12.sp, lineHeight = 16.sp, color = Brand.colors.textSecondary)
                        }
                        if (item.jobID != null) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = Brand.colors.textTertiary, modifier = Modifier.size(18.dp))
                    }
                }
            }
        }
        if (reply != null && reply.actions.isNotEmpty()) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                reply.actions.forEach { action ->
                    val confirm = action.kind == AssistantEngine.Kind.CONFIRM
                    val spent = confirm && message.spent
                    Text(
                        if (spent) L10n.t("Atlikta", "Done", "Готово") else action.label,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = if (confirm) Color.White else Brand.colors.textPrimary,
                        modifier = Modifier
                            .clip(CircleShape)
                            .then(if (confirm) Modifier.background(Brand.colors.accent.copy(alpha = if (spent) 0.4f else 1f)) else Modifier.border(1.dp, Brand.colors.divider, CircleShape))
                            .pressable(enabled = !spent) { onAction(action) }
                            .padding(horizontal = 14.dp, vertical = 8.dp),
                    )
                }
            }
        }
    }
}
