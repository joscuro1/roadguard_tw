package com.roadguard.tw.ui.alerts

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.core.content.ContextCompat
import androidx.fragment.app.Fragment
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.roadguard.tw.R
import com.roadguard.tw.data.model.AlertHistoryItem
import com.roadguard.tw.data.repository.AlertHistoryStore
import com.roadguard.tw.databinding.FragmentAlertsBinding
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class AlertsFragment : Fragment() {

    private var _binding: FragmentAlertsBinding? = null
    private val binding get() = _binding!!
    private val adapter = HistoryAdapter()

    override fun onCreateView(
        inflater: LayoutInflater, container: ViewGroup?, savedInstanceState: Bundle?
    ): View {
        _binding = FragmentAlertsBinding.inflate(inflater, container, false)
        return binding.root
    }

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        binding.alertsList.layoutManager = LinearLayoutManager(requireContext())
        binding.alertsList.adapter = adapter
        binding.btnClear.setOnClickListener {
            AlertHistoryStore.clear()
            refresh()
        }
        refresh()
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    private fun refresh() {
        val items = AlertHistoryStore.all()
        adapter.submit(items)
        binding.emptyText.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
        binding.alertsList.visibility = if (items.isEmpty()) View.GONE else View.VISIBLE
    }

    override fun onDestroyView() {
        _binding = null
        super.onDestroyView()
    }

    private class HistoryAdapter : RecyclerView.Adapter<HistoryAdapter.VH>() {
        private var data: List<AlertHistoryItem> = emptyList()
        private val fmt = SimpleDateFormat("HH:mm:ss", Locale.getDefault())

        fun submit(list: List<AlertHistoryItem>) {
            data = list
            notifyDataSetChanged()
        }

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
            val v = LayoutInflater.from(parent.context)
                .inflate(R.layout.item_alert, parent, false)
            return VH(v)
        }

        override fun getItemCount() = data.size

        override fun onBindViewHolder(holder: VH, position: Int) {
            val item = data[position]
            holder.title.text = item.title
            holder.message.text = "${item.message} · ${fmt.format(Date(item.timestampMs))}"
            holder.distance.text = "${item.distanceMeters.toInt()} m"
            if (item.isSpeeding) {
                holder.title.setTextColor(
                    ContextCompat.getColor(holder.itemView.context, R.color.danger)
                )
            } else {
                holder.title.setTextColor(
                    ContextCompat.getColor(holder.itemView.context, R.color.accent)
                )
            }
        }

        class VH(v: View) : RecyclerView.ViewHolder(v) {
            val title: TextView = v.findViewById(R.id.alert_title)
            val message: TextView = v.findViewById(R.id.alert_message)
            val distance: TextView = v.findViewById(R.id.alert_distance)
        }
    }
}
