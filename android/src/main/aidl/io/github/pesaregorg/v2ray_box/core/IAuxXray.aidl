package io.github.pesaregorg.v2ray_box.core;

import android.os.ParcelFileDescriptor;

/** Runs in its own process. Every call returns null on success, else "<code>\n<message>". */
interface IAuxXray {
    /** Starts the instance; the config is read from the pipe. */
    String run(in ParcelFileDescriptor config);

    /** Checks a config without starting it. */
    String test(in ParcelFileDescriptor config);

    void stop();
}
