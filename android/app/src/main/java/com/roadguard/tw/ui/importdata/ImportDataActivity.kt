package com.roadguard.tw.ui.importdata

import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import com.roadguard.tw.data.repository.CameraRepository
import com.roadguard.tw.data.service.CameraDataLoader
import com.roadguard.tw.databinding.ActivityImportBinding

class ImportDataActivity : AppCompatActivity() {

    private lateinit var binding: ActivityImportBinding

    private val picker = registerForActivityResult(
        ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        if (uri == null) {
            binding.statusText.text = "No file selected"
            return@registerForActivityResult
        }
        try {
            val text = contentResolver.openInputStream(uri)
                ?.bufferedReader()?.use { it.readText() }
                ?: run {
                    binding.statusText.text = "Could not read file"
                    return@registerForActivityResult
                }
            val cameras = if (text.trimStart().startsWith("[")) {
                CameraDataLoader.parseJson(text)
            } else {
                CameraDataLoader.parseCsv(text)
            }
            if (cameras.isEmpty()) {
                binding.statusText.text = "No valid camera rows found. Check CSV columns: id,lat,lng,type"
                return@registerForActivityResult
            }
            CameraRepository.setCameras(cameras)
            binding.statusText.text = "Imported ${cameras.size} cameras (active for this session)"
            Toast.makeText(this, "Loaded ${cameras.size} cameras", Toast.LENGTH_SHORT).show()
        } catch (e: Exception) {
            binding.statusText.text = "Error: ${e.message}"
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityImportBinding.inflate(layoutInflater)
        setContentView(binding.root)
        supportActionBar?.setDisplayHomeAsUpEnabled(true)
        title = "Import Camera Data"

        CameraRepository.load(this)
        binding.statusText.text = "Currently loaded: ${CameraRepository.cameras().size} cameras"

        binding.btnPick.setOnClickListener {
            picker.launch("*/*")
        }
    }

    override fun onSupportNavigateUp(): Boolean {
        finish()
        return true
    }
}
