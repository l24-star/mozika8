package com.mozika8.app

import android.app.Application

class MozikaApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Store.init(this)
        Downloads.init(this)
        Cloud.init(this)
    }
}
