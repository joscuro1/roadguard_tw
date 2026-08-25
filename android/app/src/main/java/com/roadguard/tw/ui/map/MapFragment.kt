package com.roadguard.tw.ui.map

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.fragment.app.Fragment
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.roadguard.tw.R
import com.roadguard.tw.data.model.CameraPoint
import com.roadguard.tw.data.model.LocationFix
import com.roadguard.tw.data.repository.CameraRepository
import com.roadguard.tw.data.service.AlertEngine
import com.roadguard.tw.data.service.LocationBus
import com.roadguard.tw.databinding.FragmentMapBinding

class MapFragment : Fragment() {

    private var _binding: FragmentMapBinding? = null
    private val binding get() = _binding!!
    private val adapter = CameraAdapter()
    private var lastFix: LocationFix? = null

    private val listener: (LocationFix) -> Unit = { fix ->
        lastFix = fix
        activity?.runOnUiThread { refresh(fix) }
    }

    override fun onCreateView(
        inflater: LayoutInflater, container: ViewGroup?, savedInstanceState: Bundle?
    ): View {
        _binding = FragmentMapBinding.inflate(inflater, container, false)
        return binding.root
    }

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        CameraRepository.load(requireContext())
        binding.cameraList.layoutManager = LinearLayoutManager(requireContext())
        binding.cameraList.adapter = adapter
        refresh(lastFix)
        LocationBus.subscribe(listener)
    }

    private fun refresh(fix: LocationFix?) {
        if (_binding == null) return
        val cams = CameraRepository.cameras()
        val rows = if (fix != null) {
            binding.mapStatus.text =
                "GPS ${\"%.5f\".format(fix.latitude)}, ${\"%.5f\".format(fix.longitude)} · ${cams.size} cameras"
            cams.map { cam ->
                val d = AlertEngine.distanceMeters(
                    fix.latitude, fix.longitude, cam.latitude, cam.longitude
                )
                CamRow(cam, d)
            }.sortedBy { it.distance }.take(50)
        } else {
            binding.mapStatus.text =
                "Start driving to sort cameras by distance · ${cams.size} loaded"
            cams.map { CamRow(it, null) }.take(50)
        }
        adapter.submit(rows)
    }

    override fun onDestroyView() {
        LocationBus.unsubscribe(listener)
        _binding = null
        super.onDestroyView()
    }

    data class CamRow(val camera: CameraPoint, val distance: Double?)

    private class CameraAdapter : RecyclerView.Adapter<CameraAdapter.VH>() {
        private var data: List<CamRow> = emptyList()

        fun submit(list: List<CamRow>) {
            data = list
            notifyDataSetChanged()
        }

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
            val v = LayoutInflater.from(parent.context)
                .inflate(R.layout.item_camera, parent, false)
            return VH(v)
        }

        override fun getItemCount() = data.size

        override fun onBindViewHolder(holder: VH, position: Int) {
            val row = data[position]
            val c = row.camera
            holder.title.text = c.roadName ?: c.type.name.replace('_', ' ')
            val limit = c.speedLimit?.let { "$it km/h · " } ?: ""
            holder.subtitle.text = "$limit${c.type.name.lowercase()} · ${c.id}"
            holder.distance.text = row.distance?.let { "${it.toInt()} m" } ?: "—"
        }

        class VH(v: View) : RecyclerView.ViewHolder(v) {
            val title: TextView = v.findViewById(R.id.camera_title)
            val subtitle: TextView = v.findViewById(R.id.camera_subtitle)
            val distance: TextView = v.findViewById(R.id.camera_distance)
        }
    }
}
