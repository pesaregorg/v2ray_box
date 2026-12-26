package io.github.pesaregorg.v2ray_box

import io.github.pesaregorg.v2ray_box.service.subtract
import kotlin.test.Test
import kotlin.test.assertEquals

class SubtractTest {
    @Test
    fun keepsTheRangeWithoutHoles() {
        assertEquals(listOf("0.0.0.0/0"), subtract("0.0.0.0/0", emptyList()))
    }

    @Test
    fun removesHolesExactly() {
        assertEquals(
            listOf("0.0.0.0/2", "64.0.0.0/3", "96.0.0.0/4", "112.0.0.0/5", "120.0.0.0/6", "124.0.0.0/7", "126.0.0.0/8", "128.0.0.0/1"),
            subtract("0.0.0.0/0", listOf("127.0.0.0/8")),
        )
        assertEquals(listOf("10.0.0.0/32", "10.0.0.3/32"), subtract("10.0.0.0/30", listOf("10.0.0.1/32", "10.0.0.2/32")))
        assertEquals(emptyList(), subtract("10.1.0.0/16", listOf("10.0.0.0/8")))
    }
}
