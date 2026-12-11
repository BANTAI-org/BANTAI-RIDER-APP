import 'package:flutter/material.dart';

class RescueAnnouncementLog extends StatelessWidget {
  const RescueAnnouncementLog({super.key, required this.announcements});

  final List<String> announcements;

  @override
  Widget build(BuildContext context) {
    if (announcements.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Text(
          'No incident updates received yet.',
          style: TextStyle(color: Color(0xFF96979C), fontSize: 13),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var index = 0; index < announcements.length; index++) ...[
            _RescueAnnouncement(text: announcements[index]),
            if (index < announcements.length - 1)
              const Divider(height: 1, indent: 39, endIndent: 12),
          ],
        ],
      ),
    );
  }
}

class _RescueAnnouncement extends StatelessWidget {
  const _RescueAnnouncement({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.volume_up_outlined,
              color: Color(0xFF96979C),
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 14, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
