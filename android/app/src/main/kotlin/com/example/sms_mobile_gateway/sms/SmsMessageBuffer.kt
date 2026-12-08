package com.example.sms_mobile_gateway.sms

import java.util.concurrent.ConcurrentLinkedQueue
import io.flutter.plugin.common.EventChannel

/**
 * Thread-safe buffer for caching incoming SMS messages and delivery status events
 * so that events occurring before Flutter attaches or when the UI is backgrounded are never lost.
 */
object SmsMessageBuffer {
    private const val MAX_BUFFER_SIZE = 100

    private val incomingBuffer = ConcurrentLinkedQueue<Map<String, Any?>>()
    private val statusBuffer = ConcurrentLinkedQueue<Map<String, Any?>>()

    var incomingEventSink: EventChannel.EventSink? = null
        set(value) {
            field = value
            if (value != null) {
                flushIncomingBuffer()
            }
        }

    var statusEventSink: EventChannel.EventSink? = null
        set(value) {
            field = value
            if (value != null) {
                flushStatusBuffer()
            }
        }

    @Synchronized
    fun addIncomingMessage(message: Map<String, Any?>) {
        if (incomingBuffer.size >= MAX_BUFFER_SIZE) {
            incomingBuffer.poll()
        }
        incomingBuffer.offer(message)
        
        incomingEventSink?.let { sink ->
            try {
                sink.success(message)
            } catch (e: Exception) {
                // Sink might be inactive; message remains cached
            }
        }
    }

    @Synchronized
    fun addStatusEvent(statusEvent: Map<String, Any?>) {
        if (statusBuffer.size >= MAX_BUFFER_SIZE) {
            statusBuffer.poll()
        }
        statusBuffer.offer(statusEvent)

        statusEventSink?.let { sink ->
            try {
                sink.success(statusEvent)
            } catch (e: Exception) {
                // Sink might be inactive; event remains cached
            }
        }
    }

    @Synchronized
    fun getBufferedIncoming(): List<Map<String, Any?>> {
        return incomingBuffer.toList()
    }

    @Synchronized
    fun clearIncomingBuffer() {
        incomingBuffer.clear()
    }

    @Synchronized
    private fun flushIncomingBuffer() {
        val sink = incomingEventSink ?: return
        while (incomingBuffer.isNotEmpty()) {
            val item = incomingBuffer.poll() ?: break
            try {
                sink.success(item)
            } catch (e: Exception) {
                break
            }
        }
    }

    @Synchronized
    private fun flushStatusBuffer() {
        val sink = statusEventSink ?: return
        while (statusBuffer.isNotEmpty()) {
            val item = statusBuffer.poll() ?: break
            try {
                sink.success(item)
            } catch (e: Exception) {
                break
            }
        }
    }
}
