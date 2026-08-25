package com.roadguard.tw.ui.settings

import android.content.Intent
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import androidx.fragment.app.Fragment
import com.roadguard.tw.databinding.FragmentSettingsBinding
import com.roadguard.tw.ui.importdata.ImportDataActivity
import com.roadguard.tw.util.Prefs

class SettingsFragment : Fragment() {

    private var _binding: FragmentSettingsBinding? = null
    private val binding get() = _binding!!

    override fun onCreateView(
        inflater: LayoutInflater, container: ViewGroup?, savedInstanceState: Bundle?
    ): View {
        _binding = FragmentSettingsBinding.inflate(inflater, container, false)
        return binding.root
    }

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)

        binding.switchDark.isChecked = Prefs.darkMode
        binding.switchNight.isChecked = Prefs.nightMode

        binding.switchDark.setOnCheckedChangeListener { _, checked ->
            Prefs.darkMode = checked
        }
        binding.switchNight.setOnCheckedChangeListener { _, checked ->
            Prefs.nightMode = checked
        }

        when (Prefs.language) {
            "en" -> binding.langEn.isChecked = true
            else -> binding.langZh.isChecked = true
        }
        binding.radioLanguage.setOnCheckedChangeListener { _, id ->
            Prefs.language = if (id == binding.langEn.id) "en" else "zh"
        }

        when (Prefs.vehicleType) {
            "heavy_motorcycle" -> binding.vehHeavy.isChecked = true
            "car" -> binding.vehCar.isChecked = true
            "truck" -> binding.vehTruck.isChecked = true
            "bus" -> binding.vehBus.isChecked = true
            else -> binding.vehScooter.isChecked = true
        }
        binding.radioVehicle.setOnCheckedChangeListener { _, id ->
            Prefs.vehicleType = when (id) {
                binding.vehHeavy.id -> "heavy_motorcycle"
                binding.vehCar.id -> "car"
                binding.vehTruck.id -> "truck"
                binding.vehBus.id -> "bus"
                else -> "scooter"
            }
        }

        val dist = Prefs.alertDistance
        binding.seekAlertDistance.progress = ((dist - 100) / 50).toInt().coerceIn(0, 14)
        updateDistanceLabel()
        binding.seekAlertDistance.setOnSeekBarChangeListener(
            object : android.widget.SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(
                    seekBar: android.widget.SeekBar?, progress: Int, fromUser: Boolean
                ) {
                    Prefs.alertDistance = 100f + progress * 50f
                    updateDistanceLabel()
                }
                override fun onStartTrackingTouch(seekBar: android.widget.SeekBar?) {}
                override fun onStopTrackingTouch(seekBar: android.widget.SeekBar?) {}
            }
        )

        binding.btnImport.setOnClickListener {
            startActivity(Intent(requireContext(), ImportDataActivity::class.java))
        }
        binding.btnDonate.setOnClickListener {
            startActivity(Intent(requireContext(), DonationActivity::class.java))
        }
        binding.btnPrivacy.setOnClickListener {
            startActivity(Intent(requireContext(), PrivacyPolicyActivity::class.java))
        }
    }

    private fun updateDistanceLabel() {
        binding.alertDistanceLabel.text =
            "Alert Distance: ${Prefs.alertDistance.toInt()} m"
    }

    override fun onDestroyView() {
        _binding = null
        super.onDestroyView()
    }
}
