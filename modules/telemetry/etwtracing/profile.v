module etwtracing

pub const instance_name = 'Zed'
pub const builtin_profiles = ['CPU.Verbose.Memory', 'GPU.Light.Memory', 'DiskIO.Light.Memory',
	'FileIO.Light.Memory']

pub fn heap_tracing_profile(heap_pid ?u32) string {
	mut heap_provider := ''
	mut heap_collector := ''
	if pid := heap_pid {
		heap_provider = '
    <HeapEventProvider Id="ZedHeapProvider">
      <HeapProcessIds Operation="Set">
        <HeapProcessId Value="${pid}"/>
      </HeapProcessIds>
    </HeapEventProvider>'
		heap_collector = '
      <Collectors Operation="Add">
        <HeapEventCollectorId Value="HeapCollector_WPRHeapCollector">
          <HeapEventProviders Operation="Set">
            <HeapEventProviderId Value="ZedHeapProvider"/>
          </HeapEventProviders>
        </HeapEventCollectorId>
      </Collectors>'
	}
	return '<?xml version="1.0" encoding="utf-8"?>
<WindowsPerformanceRecorder Version="1.0" Author="Zed Industries">
  <Profiles>
    ${heap_provider}

    <Profile Id="ZedHeap.Verbose.Memory" Base="Heap.Verbose.Memory" Name="ZedHeap" DetailLevel="Verbose" LoggingMode="Memory" Description="Heap tracing">
      ${heap_collector}
    </Profile>
  </Profiles>

  <TraceMergeProperties>
    <TraceMergeProperty Id="TraceMerge_Default" Name="TraceMerge_Default">
      <FileCompression Value="true"/>
    </TraceMergeProperty>
  </TraceMergeProperties>
</WindowsPerformanceRecorder>'
}
