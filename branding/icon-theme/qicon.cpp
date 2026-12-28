#include <QApplication>
#include <QIcon>
#include <QImage>
#include <QStringList>
#include <QDir>
#include <QDebug>
int main(int argc,char **argv){
  QApplication app(argc,argv);
  if(argc!=2) return 1;
  QString root=QString::fromLocal8Bit(argv[1]);
  QIcon::setThemeSearchPaths({root,"/usr/share/icons"});
  const QStringList variants={"AyusOS-Icons","AyusOS-Icons-Light"};
  const QList<QPair<QString,QString>> owned={
    {"folder","scalable/places/folder.svg"},
    {"inode-directory","scalable/places/inode-directory.svg"},
    {"user-home","scalable/places/user-home.svg"},
    {"org.kde.dolphin","scalable/apps/org.kde.dolphin.svg"},
    {"firefox","scalable/apps/firefox.svg"},
    {"thunderbird","scalable/apps/thunderbird.svg"},
    {"org.gimp.GIMP","scalable/apps/org.gimp.GIMP.svg"},
    {"org.kde.ktorrent","scalable/apps/org.kde.ktorrent.svg"},
    {"org.gnome.DiskUtility","scalable/apps/org.gnome.DiskUtility.svg"},
    {"btop","scalable/apps/btop.svg"},
    {"htop","scalable/apps/htop.svg"},
    {"libreoffice-writer","scalable/apps/libreoffice-writer.svg"},
    {"com.mitchellh.ghostty","scalable/apps/com.mitchellh.ghostty.svg"},
    {"org.kde.spectacle","scalable/apps/org.kde.spectacle.svg"},
    {"ayusos-software","128x128/apps/ayusos-software.png"}
  };
  for(const QString &theme:variants){
    QIcon::setThemeName(theme);
    for(const auto &pair:owned){
      for(int size:{16,32,64,128}){
        QImage actual=QIcon::fromTheme(pair.first).pixmap(size,size).toImage();
        QImage direct=QIcon(root+"/"+theme+"/"+pair.second).pixmap(size,size).toImage();
        if(actual.isNull()||actual!=direct){qCritical()<<theme<<pair.first<<size;return 2;}
      }
    }
    for(const QString &name:QStringList{"document-save","edit-copy","dialog-warning","audio-volume-high","network-wireless","dialog-error"}){
      if(QIcon::fromTheme(name).pixmap(32,32).isNull()){qCritical()<<"fallback missing"<<theme<<name;return 3;}
    }
    qInfo()<<theme<<"QT_ICON_RESOLUTION_PASS";
  }
  return 0;
}
