import '../../../core/network/api_client.dart';
import '../../../data/datasources/comms_remote_data_source.dart';
import '../../../data/datasources/rider_remote_data_source.dart';
import '../../../data/repositories/sos_repository_impl.dart';
import '../../../data/services/realtimekit_voice_service.dart';
import 'rescue_controller.dart';

RescueController createRescueController() {
  final api = ApiClient();
  return RescueController(
    SosRepositoryImpl(RiderRemoteDataSource(api)),
    commsDataSource: CommsRemoteDataSource(api),
    voiceService: RealtimeKitVoiceService(),
  );
}
