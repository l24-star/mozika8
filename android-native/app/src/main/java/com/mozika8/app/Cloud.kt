package com.mozika8.app

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.browser.customtabs.CustomTabsIntent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.util.concurrent.TimeUnit

data class CloudUser(val id: String, val email: String, val name: String = "")

object Cloud {
    private const val PREFS = "mozika8_cloud"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val client = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build()

    private val _user = MutableStateFlow<CloudUser?>(null)
    val user: StateFlow<CloudUser?> = _user

    private val _busy = MutableStateFlow(false)
    val busy: StateFlow<Boolean> = _busy

    private val _status = MutableStateFlow("")
    val status: StateFlow<String> = _status

    private var accessToken: String? = null
    private var refreshToken: String? = null
    private var expiresAt: Long = 0L
    private var prefs: android.content.SharedPreferences? = null
    private var pushJob: Job? = null

    val configured: Boolean get() = Config.configured

    fun init(context: Context) {
        prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        accessToken = prefs?.getString("access", null)
        refreshToken = prefs?.getString("refresh", null)
        expiresAt = prefs?.getLong("expires", 0L) ?: 0L
        val id = prefs?.getString("uid", null)
        val email = prefs?.getString("email", null)
        if (id != null && email != null) {
            _user.value = CloudUser(id, email, prefs?.getString("name", "").orEmpty())
        }
        if (configured && _user.value != null) {
            scope.launch { refreshIfNeeded(); loadUser() }
        }
    }

    /* ---------------- auth ---------------- */

    fun signIn(context: Context) {
        if (!configured) {
            _status.value = "Cloud is not configured in this build."
            return
        }
        val url = "${Config.SUPABASE_URL}/auth/v1/authorize?provider=google" +
            "&redirect_to=${Uri.encode(Config.AUTH_REDIRECT)}"
        try {
            CustomTabsIntent.Builder()
                .setShowTitle(true)
                .build()
                .launchUrl(context, Uri.parse(url))
        } catch (e: Exception) {
            _status.value = "No browser available for Google sign-in."
        }
    }

    fun signOut() {
        accessToken = null
        refreshToken = null
        expiresAt = 0
        _user.value = null
        prefs?.edit()?.clear()?.apply()
        _status.value = "Signed out."
    }

    /** Called by MainActivity when Supabase redirects to mozika8://auth#... */
    fun handleRedirect(context: Context, intent: Intent): Boolean {
        val data: Uri = intent.data ?: return false
        if (data.scheme != "mozika8") return false
        val raw = data.fragment ?: data.query ?: return false
        val params = raw.split("&").associate {
            val i = it.indexOf('=')
            if (i < 0) it to "" else it.substring(0, i) to Uri.decode(it.substring(i + 1))
        }
        val access = params["access_token"] ?: return false
        accessToken = access
        refreshToken = params["refresh_token"]
        expiresAt = System.currentTimeMillis() + (params["expires_in"]?.toLongOrNull() ?: 3600) * 1000
        persist()
        scope.launch {
            loadUser()
            if (_user.value != null) {
                _status.value = "Signed in"
                syncNow()
            } else {
                _status.value = "Sign-in did not complete."
            }
        }
        return true
    }

    private fun persist() {
        prefs?.edit()
            ?.putString("access", accessToken)
            ?.putString("refresh", refreshToken)
            ?.putLong("expires", expiresAt)
            ?.putString("uid", _user.value?.id)
            ?.putString("email", _user.value?.email)
            ?.putString("name", _user.value?.name)
            ?.apply()
    }

    private suspend fun refreshIfNeeded(): Boolean {
        val token = accessToken ?: return false
        if (System.currentTimeMillis() < expiresAt - 60_000) return true
        val rt = refreshToken ?: return false
        return withContext(Dispatchers.IO) {
            try {
                val body = JSONObject().put("refresh_token", rt).toString()
                    .toRequestBody("application/json".toMediaType())
                val req = Request.Builder()
                    .url("${Config.SUPABASE_URL}/auth/v1/token?grant_type=refresh_token")
                    .header("apikey", Config.SUPABASE_ANON_KEY)
                    .header("Content-Type", "application/json")
                    .post(body)
                    .build()
                client.newCall(req).execute().use { res ->
                    val text = res.body?.string().orEmpty()
                    if (!res.isSuccessful) return@withContext false
                    val o = JSONObject(text)
                    accessToken = o.optString("access_token")
                    refreshToken = o.optString("refresh_token").ifBlank { rt }
                    expiresAt = System.currentTimeMillis() + o.optLong("expires_in", 3600) * 1000
                    prefs?.edit()?.putString("access", accessToken)
                        ?.putString("refresh", refreshToken)?.putLong("expires", expiresAt)?.apply()
                    true
                }
            } catch (e: Exception) {
                false
            }
        }
    }

    private suspend fun loadUser(): Boolean = withContext(Dispatchers.IO) {
        if (!refreshIfNeeded()) return@withContext false
        val token = accessToken ?: return@withContext false
        try {
            val req = Request.Builder()
                .url("${Config.SUPABASE_URL}/auth/v1/user")
                .header("apikey", Config.SUPABASE_ANON_KEY)
                .header("Authorization", "Bearer $token")
                .build()
            client.newCall(req).execute().use { res ->
                if (!res.isSuccessful) return@withContext false
                val o = JSONObject(res.body?.string().orEmpty())
                val id = o.optString("id")
                val email = o.optString("email")
                val meta = o.optJSONObject("user_metadata")
                val name = meta?.optString("full_name").orEmpty()
                    .ifBlank { meta?.optString("name").orEmpty() }
                if (id.isBlank()) return@withContext false
                _user.value = CloudUser(id, email, name)
                persist()
                true
            }
        } catch (e: Exception) {
            false
        }
    }

    /* ---------------- sync ---------------- */

    fun markDirty() {
        if (!configured || _user.value == null) return
        pushJob?.cancel()
        pushJob = scope.launch {
            delay(4000)
            push()
        }
    }

    @Suppress("UNUSED_PARAMETER")
    fun requestSync() {
        scope.launch {
            _busy.value = true
            try {
                if (!refreshIfNeeded()) {
                    _status.value = "Sign in to sync."
                } else {
                    pull()
                    push()
                    Store.markSynced()
                    _status.value = "Synced just now."
                }
            } finally {
                _busy.value = false
            }
        }
    }

    fun syncNow() = requestSync()

    private suspend fun push() = withContext(Dispatchers.IO) {
        val user = _user.value ?: return@withContext
        if (!refreshIfNeeded()) return@withContext
        val token = accessToken ?: return@withContext
        try {
            val data = Store.exportJson()
            val body = JSONObject()
                .put("user_id", user.id)
                .put("data", data)
                .put("updated_at", System.currentTimeMillis())
                .toString()
                .toRequestBody("application/json".toMediaType())
            val req = Request.Builder()
                .url("${Config.SUPABASE_URL}/rest/v1/mozika8_state?on_conflict=user_id")
                .header("apikey", Config.SUPABASE_ANON_KEY)
                .header("Authorization", "Bearer $token")
                .header("Content-Type", "application/json")
                .header("Prefer", "resolution=merge-duplicates,return=minimal")
                .post(body)
                .build()
            client.newCall(req).execute().use { res ->
                if (res.isSuccessful) {
                    Store.markSynced()
                    _status.value = "Saved to cloud."
                }
            }
        } catch (e: Exception) {
            _status.value = "Cloud save failed."
        }
    }

    private suspend fun pull() = withContext(Dispatchers.IO) {
        val user = _user.value ?: return@withContext
        if (!refreshIfNeeded()) return@withContext
        val token = accessToken ?: return@withContext
        try {
            val req = Request.Builder()
                .url("${Config.SUPABASE_URL}/rest/v1/mozika8_state?select=data&user_id=eq.${user.id}")
                .header("apikey", Config.SUPABASE_ANON_KEY)
                .header("Authorization", "Bearer $token")
                .build()
            client.newCall(req).execute().use { res ->
                if (!res.isSuccessful) return@withContext
                val arr = org.json.JSONArray(res.body?.string().orEmpty())
                if (arr.length() == 0) return@withContext
                val data = arr.getJSONObject(0).opt("data")
                if (data is JSONObject) Store.mergeJson(data)
            }
        } catch (e: Exception) {
            _status.value = "Cloud pull failed."
        }
    }
}
